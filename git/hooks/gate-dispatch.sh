#!/usr/bin/env bash
# 全リポジトリ共通ゲート (core.hooksPath) のディスパッチャ。
# ~/.config/git/hooks (git/hooks/ へのディレクトリのリンク) にある各 hook 名の symlink から呼ばれ、
# $0 の名前で hook 種別を判定する。core.hooksPath は git/gate.gitconfig で設定する。
#
# 役割:
# - リポジトリ固有の hook (<git-common-dir>/hooks/<name>) へ連鎖する。core.hooksPath を設定すると
#   git は .git/hooks を見なくなるため、この連鎖が無いと既存の pre-commit shim や
#   relink (post-merge / post-checkout) が無言で止まってしまう
# - pre-commit では共通チェック (git/pre-commit-global.yaml) を実行する
#
# 共通チェックの opt-out (いずれか。連鎖は続ける):
# - 環境変数 GLOBAL_GATE_SKIP=1
# - git config gate.skip true (リポジトリの local 設定)
# - <git-common-dir>/GATE_DISABLED ファイルの存在 (worktree では本体の .git、submodule では .git/modules/<name>)
#
# 終了コードは各ステップの結果を集計し、1つでも失敗していれば非ゼロで終わる。

hook_name=$(basename "$0")

# 自身の実パスを解決し、設定ファイル (pre-commit-global.yaml / typos-global.toml) のある
# gate_home (= 実ファイルのあるディレクトリの親) を求める。
# macOS の readlink は -f 非対応のため symlink を1つずつ辿り、ディレクトリのリンクは cd -P で解決する
self_path=$0
while [ -L "$self_path" ]; do
  link_dir=$(dirname "$self_path")
  target=$(readlink "$self_path")
  case $target in
    /*) self_path=$target ;;
    *) self_path="$link_dir/$target" ;;
  esac
done
self_dir=$(cd -P "$(dirname "$self_path")" && pwd -P)
gate_home=$(dirname "$self_dir")

# git リポジトリ外では何もしない
common_dir=$(git rev-parse --git-common-dir 2>/dev/null) || exit 0
case $common_dir in
  /*) ;;
  *) common_dir="$PWD/$common_dir" ;;
esac

status=0
chained=0

# リポジトリ固有の hook へ連鎖する (サンプルファイルは実行権限が無いため自然に除外される)
local_hook="$common_dir/hooks/$hook_name"
if [ -x "$local_hook" ]; then
  chained=1
  "$local_hook" "$@" || status=$?
fi

# pre-commit 以外は連鎖のみで終了する
if [ "$hook_name" != "pre-commit" ]; then
  exit "$status"
fi

# --- ここから pre-commit の共通チェック ---

repo_root=$(git rev-parse --show-toplevel 2>/dev/null) || exit "$status"
repo_config="$repo_root/.pre-commit-config.yaml"
global_config="$gate_home/pre-commit-global.yaml"

# opt-out 判定 (共通チェックのみスキップし、連鎖の結果で終了する)
if [ "${GLOBAL_GATE_SKIP:-}" = "1" ] \
  || [ "$(git config --bool gate.skip 2>/dev/null || true)" = "true" ] \
  || [ -e "$common_dir/GATE_DISABLED" ]; then
  exit "$status"
fi

# pre-commit が無い環境では共通チェックを丸ごと止めず、警告して素通りする (fail-open)。
# セットアップ直後のマシン等で全リポジトリのコミットが詰まる事故を避けるため
if ! command -v pre-commit >/dev/null 2>&1; then
  echo "⚠️ pre-commit が見つからないため、共通ゲートのチェックをスキップしました" >&2
  exit "$status"
fi

# リポジトリ自身の pre-commit 設定があり、ローカル hook が install されていない場合は
# 代わりに実行する (core.hooksPath があると pre-commit install は拒否されるため、通常はこちらで動く)
if [ "$chained" -eq 0 ] && [ -f "$repo_config" ]; then
  (cd "$repo_root" && pre-commit run) || status=$?
fi

# リポジトリの設定が共通 suite の hook (id) をすべて含む場合は、重複するため共通 suite を省略する。
# コメントアウトされた hook は数えない。共通設定から id を読めないときは省略せず実行する (失敗として表に出すため)
if [ -f "$repo_config" ]; then
  ids=0
  missing=0
  while IFS= read -r id; do
    ids=$((ids + 1))
    if ! sed 's/#.*//' "$repo_config" | grep -Eq "(^|[[:space:]-])id:[[:space:]]*['\"]?${id}['\"]?[[:space:]]*$"; then
      missing=1
      break
    fi
  done < <(sed -n 's/^[[:space:]]*- id:[[:space:]]*//p' "$global_config" 2>/dev/null)
  if [ "$ids" -gt 0 ] && [ "$missing" -eq 0 ]; then
    exit "$status"
  fi
fi

# typos / shellcheck (PATH 上のバイナリを使う hook) が無い環境では、その hook だけ飛ばす
skip_ids=${SKIP:-}
for tool in typos shellcheck; do
  command -v "$tool" >/dev/null 2>&1 || skip_ids="${skip_ids:+$skip_ids,}$tool"
done

# GLOBAL_GATE_HOME は pre-commit-global.yaml の typos が共通の許可語リストを参照するのに使う
(cd "$repo_root" && SKIP=$skip_ids GLOBAL_GATE_HOME=$gate_home pre-commit run --config "$global_config") || status=$?

exit "$status"
