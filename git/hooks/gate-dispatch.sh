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
# - 保護ブランチ (main / master と、refs/remotes/<push 先のリモート>/HEAD が指すブランチ。
#   pre-commit では origin/HEAD) を守る。連鎖より前に判定し、止めるときはすぐ止める
#   - pre-commit: 保護ブランチ上の commit を止める (unborn HEAD の最初の commit と detached HEAD は通す)
#   - pre-push: リモートに既にある保護ブランチの更新・削除と、fast-forward でない更新 (force push) を止める
#     (タグは対象外)
#   - 判定に使う git コマンドが失敗したときは止める
#
# 共通チェックの opt-out (いずれか。連鎖と、リポジトリ自身の pre-commit 設定の代行実行は続ける):
# - 環境変数 GLOBAL_GATE_SKIP=1
# - git config gate.skip true (リポジトリの local 設定)
# - <git-common-dir>/GATE_DISABLED ファイルの存在 (worktree では本体の .git、submodule では .git/modules/<name>)
#
# 保護ブランチの判定は上記の opt-out では外れない (エージェントが環境変数 1 つでゲートを外せないようにするため)。
# 利用者が意図して外すときは git commit --no-verify / git push --no-verify を使う。
#
# 共通チェックも保護も効かない条件 (git がこのゲートを呼ばないため):
# - リポジトリが自前の core.hooksPath を設定している (husky 等)
# - ~/.config/git/gate.gitconfig へのリンクが無い (include が無視される)
# - --no-verify、git -c core.hooksPath=... での実行
# また、pre-commit を通らない操作 (merge / cherry-pick / rebase / am など) は保護ブランチ上でも
# commit の時点では止まらない (push の時点で止まる)。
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

# 保護ブランチの判定で止めるときのメッセージを出す
gate_block() {
  echo "共通ゲート: $*" >&2
}

# 保護ブランチの判定に使う git コマンドが失敗したとき (止める側に倒す)
gate_check_failed() {
  gate_block "保護ブランチの判定に失敗したため止めました ($*)"
}

# refs/remotes/<リモート>/HEAD が指すブランチ名を出力する (無ければ何も出力しない)
remote_default_branch() {
  local remote=$1 head_ref target rc
  head_ref="refs/remotes/$remote/HEAD"
  # URL を直接指定した push ではリモート名が無く、ref 名として不正になる
  git check-ref-format "$head_ref"
  rc=$?
  case $rc in
    0) ;;
    1) return 0 ;;
    *) return 1 ;;
  esac
  target=$(git symbolic-ref -q "$head_ref")
  rc=$?
  case $rc in
    0) echo "${target#refs/remotes/"$remote"/}" ;;
    1) ;; # 無い、または symbolic ref でない
    *) return 1 ;;
  esac
}

# $1 のブランチが保護対象か ($2 は保護対象に加える、リモートの HEAD が指すブランチ)
is_protected_branch() {
  case $1 in
    main | master) return 0 ;;
  esac
  [ -n "$2" ] && [ "$1" = "$2" ]
}

# sha が 0 (ref が無い) か。SHA-1 / SHA-256 のどちらの長さでも判定する
is_zero_sha() {
  case $1 in
    *[!0]*) return 1 ;;
    *) return 0 ;;
  esac
}

# pre-commit: 保護ブランチ上の commit を止める
check_commit_protection() {
  local head_ref rc branch default_branch
  head_ref=$(git symbolic-ref -q HEAD)
  rc=$?
  case $rc in
    0) ;;
    1) return 0 ;; # detached HEAD
    *)
      gate_check_failed "git symbolic-ref HEAD"
      return 1
      ;;
  esac

  # まだ commit が無い (unborn HEAD) 最初の commit は通す (新規リポジトリの作成で必要)
  git rev-parse -q --verify "$head_ref" >/dev/null
  rc=$?
  case $rc in
    0) ;;
    1) return 0 ;;
    *)
      gate_check_failed "git rev-parse $head_ref"
      return 1
      ;;
  esac

  branch=${head_ref#refs/heads/}
  default_branch=$(remote_default_branch origin) || {
    gate_check_failed "git symbolic-ref refs/remotes/origin/HEAD"
    return 1
  }
  if is_protected_branch "$branch" "$default_branch"; then
    gate_block "保護ブランチ ($branch) には commit できません。作業ブランチを作ってから commit してください (例: git switch -c fix-<内容>)"
    return 1
  fi
}

# pre-push: 標準入力の各行 (<local ref> <local sha> <remote ref> <remote sha>) を検査する
# $1 は push 先のリモート名 (URL を直接指定したときは URL)、$2 は push の入力
check_push_protection() {
  local remote=$1 rest=$2 default_branch blocked=0 rc line
  local local_ref local_sha remote_ref remote_sha branch
  local nl='
'
  default_branch=$(remote_default_branch "$remote") || {
    gate_check_failed "git symbolic-ref refs/remotes/$remote/HEAD"
    return 1
  }

  # 1 行ずつ処理する。here document は bash 3.2 だと一時ファイルを使い、作れないと検査が黙って飛ぶため使わない
  while [ -n "$rest" ]; do
    line=${rest%%"$nl"*}
    if [ "$line" = "$rest" ]; then
      rest=
    else
      rest=${rest#*"$nl"}
    fi
    # 空白で 4 つの欄に分ける (glob の展開は止めておく)
    set -f
    # shellcheck disable=SC2086
    set -- $line
    set +f
    local_ref=${1:-} local_sha=${2:-} remote_ref=${3:-} remote_sha=${4:-}
    [ -n "$local_ref" ] || continue
    case $remote_ref in
      refs/tags/*) continue ;;
    esac

    # リモートに既にある保護ブランチは、更新も削除も止める (リモートにまだ無い最初の push は通す)
    case $remote_ref in
      refs/heads/*)
        branch=${remote_ref#refs/heads/}
        if is_protected_branch "$branch" "$default_branch" && ! is_zero_sha "$remote_sha"; then
          gate_block "保護ブランチ ($branch) への push はできません ($remote_ref の更新・削除)。作業ブランチを push して PR を作ってください"
          blocked=1
          continue
        fi
        ;;
    esac

    # 新規作成 (remote sha が 0) と削除 (local sha が 0) 以外は、fast-forward でない更新 (force push) を止める
    if is_zero_sha "$local_sha" || is_zero_sha "$remote_sha"; then
      continue
    fi
    if ! git cat-file -e "$remote_sha" 2>/dev/null; then
      gate_block "リモートの $remote_ref ($remote_sha) が手元に無く、fast-forward か判定できません。git fetch してから push し直してください"
      blocked=1
      continue
    fi
    git merge-base --is-ancestor "$remote_sha" "$local_sha"
    rc=$?
    case $rc in
      0) ;;
      1)
        gate_block "fast-forward でない push (force push) はできません ($local_ref -> $remote_ref)。履歴を書き換えずに、commit を足して push してください"
        blocked=1
        ;;
      *)
        gate_check_failed "git merge-base --is-ancestor $remote_sha $local_sha"
        blocked=1
        ;;
    esac
  done

  [ "$blocked" -eq 0 ]
}

# git リポジトリ外では何もしない (保護ブランチを判定する hook では、判定できないので止める)
common_dir=$(git rev-parse --git-common-dir 2>/dev/null) || {
  case $hook_name in
    pre-commit | pre-push)
      gate_check_failed "git rev-parse --git-common-dir"
      exit 1
      ;;
  esac
  exit 0
}
case $common_dir in
  /*) ;;
  *) common_dir="$PWD/$common_dir" ;;
esac

# 保護ブランチの判定 (opt-out では外れない)。連鎖より前に行い、止めるときはすぐ止める
case $hook_name in
  pre-commit)
    check_commit_protection || exit 1
    ;;
  pre-push)
    # 標準入力はリポジトリ固有の pre-push hook にも同じ内容で渡すため、末尾の改行まで保ったまま読み切る
    push_input=$(cat && echo x) || {
      gate_check_failed "標準入力の読み込み"
      exit 1
    }
    push_input=${push_input%x}
    check_push_protection "${1:-}" "$push_input" || exit 1
    ;;
esac

status=0
chained=0

# リポジトリ固有の hook へ連鎖する (サンプルファイルは実行権限が無いため自然に除外される)
local_hook="$common_dir/hooks/$hook_name"
if [ -x "$local_hook" ]; then
  chained=1
  if [ "$hook_name" = "pre-push" ]; then
    printf '%s' "$push_input" | "$local_hook" "$@" || status=$?
  else
    "$local_hook" "$@" || status=$?
  fi
fi

# pre-commit 以外は連鎖のみで終了する
if [ "$hook_name" != "pre-commit" ]; then
  exit "$status"
fi

# --- ここから pre-commit の共通チェック ---

repo_root=$(git rev-parse --show-toplevel 2>/dev/null) || exit "$status"
repo_config="$repo_root/.pre-commit-config.yaml"

has_pre_commit=0
if command -v pre-commit >/dev/null 2>&1; then
  has_pre_commit=1
fi

# リポジトリ自身の pre-commit 設定があり、ローカル hook が install されていない場合は
# 代わりに実行する (core.hooksPath があると pre-commit install は拒否されるため、通常はこちらで動く)。
# リポジトリ自身のチェックなので、共通チェックの opt-out では止めない
if [ "$has_pre_commit" -eq 1 ] && [ "$chained" -eq 0 ] && [ -f "$repo_config" ]; then
  (cd "$repo_root" && pre-commit run) || status=$?
fi

# opt-out 判定 (共通チェックだけをスキップする)
if [ "${GLOBAL_GATE_SKIP:-}" = "1" ] \
  || [ "$(git config --bool gate.skip 2>/dev/null || true)" = "true" ] \
  || [ -e "$common_dir/GATE_DISABLED" ]; then
  exit "$status"
fi

# pre-commit が無い環境では共通チェックを丸ごと止めず、警告して素通りする (fail-open)。
# セットアップ直後のマシン等で全リポジトリのコミットが詰まる事故を避けるため
if [ "$has_pre_commit" -eq 0 ]; then
  echo "⚠️ pre-commit が見つからないため、共通ゲートのチェックをスキップしました" >&2
  exit "$status"
fi

# 共通 suite はリポジトリの設定に同じ hook があっても実行する。
# hook の id が同じでも stages などの実行条件まで同じとは限らず、リポジトリ側の設定で共通チェックが弱まるため

# typos / shellcheck (PATH 上のバイナリを使う hook) が無い環境では、その hook だけ飛ばす
skip_ids=${SKIP:-}
for tool in typos shellcheck; do
  command -v "$tool" >/dev/null 2>&1 || skip_ids="${skip_ids:+$skip_ids,}$tool"
done

# GLOBAL_GATE_HOME は pre-commit-global.yaml の typos が共通の許可語リストを参照するのに使う
(cd "$repo_root" && SKIP=$skip_ids GLOBAL_GATE_HOME=$gate_home pre-commit run --config "$gate_home/pre-commit-global.yaml") || status=$?

exit "$status"
