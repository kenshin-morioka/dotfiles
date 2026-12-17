#!/bin/bash -p
# 全リポジトリ共通ゲート (core.hooksPath) のディスパッチャ。
# ~/.config/git/hooks (git/hooks/ へのディレクトリのリンク) にある各 hook 名の symlink から呼ばれ、
# $0 の名前で hook 種別を判定する。core.hooksPath は git/gate.gitconfig で設定する。
# shebang の -p (privileged mode) で、BASH_ENV / ENV のファイルと、環境から渡された関数・SHELLOPTS を読ませない
# (hook を即 0 で終わらせたり、git などを関数で差し替えたりさせないため)
#
# 役割:
# - リポジトリ固有の hook (<git-common-dir>/hooks/<name>) へ連鎖する。core.hooksPath を設定すると
#   git は .git/hooks を見なくなるため、この連鎖が無いと既存の pre-commit shim や
#   relink (post-merge / post-checkout) が無言で止まってしまう
# - pre-commit では共通チェック (git/pre-commit-global.yaml) を実行する
# - 保護ブランチ (main / master と、refs/remotes/<リモート>/HEAD が指すブランチ。大文字小文字は区別しない) を守る。
#   連鎖より前に判定し、止めるときはすぐ止める。判定に使う git コマンドの失敗や、想定外の入力でも止める
#   - pre-commit / pre-merge-commit / pre-applypatch: 保護ブランチ上の commit・merge commit・git am を止める
#     (リモートの HEAD は origin のものを使う)。unborn HEAD の最初の commit と detached HEAD は通す。
#     リモートが 1 つも無いリポジトリも通す (守る対象はリモートの保護ブランチで、push は pre-push で判定するため。
#     テストの一時リポジトリなどを止めないように)
#   - pre-push: リモートに既にある保護ブランチの更新・削除と、fast-forward でない更新 (force push) を止める。
#     タグは対象外。リモートにまだ無い保護ブランチへの最初の push は、名前の表記が完全に一致するときだけ通す
#
# 共通チェックの opt-out (いずれか。連鎖と、リポジトリ自身の pre-commit 設定の代行実行は続ける):
# - 環境変数 GLOBAL_GATE_SKIP=1
# - git config gate.skip true (リポジトリの local 設定)
# - <git-common-dir>/GATE_DISABLED ファイルの存在 (worktree では本体の .git、submodule では .git/modules/<name>)
#
# 保護ブランチの判定は上記の opt-out では外れない (エージェントが環境変数 1 つでゲートを外せないようにするため)。
# 利用者が意図して外すときは git commit --no-verify / git push --no-verify を使う。
#
# 共通チェックも保護も効かない条件 (git がこのゲートを呼ばない、またはゲートの設定を差し替えられるため):
# - リポジトリが自前の core.hooksPath を設定している (husky 等)
# - ~/.config/git/gate.gitconfig へのリンクが無い (include が無視される)
# - --no-verify (git commit -n を含む)、git -c core.hooksPath=... での実行
# - git の設定を差し替える環境変数 (HOME、GIT_CONFIG_GLOBAL、GIT_CONFIG_COUNT / GIT_CONFIG_KEY_<n> /
#   GIT_CONFIG_VALUE_<n>、GIT_CONFIG_PARAMETERS)。エージェントによる差し替えは、エージェント側の hook で止める
#   (agents の PR #83)
# - git send-pack (pre-push を通らない)
# - GitHub 上の操作 (gh api での ref の更新、Web UI)
# 保護の一部が効かない条件:
# - commit を作る hook を通らない操作 (fast-forward の merge、cherry-pick、revert、rebase) は、保護ブランチ上でも
#   その時点では止まらない (push の時点で止まる)
# - URL を直接指定した push ではリモート名が無いため、main / master 以外の既定ブランチ (origin/HEAD の指すもの) は守らない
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

# refs/remotes/<リモート>/HEAD が読めないとき
gate_remote_head_broken() {
  gate_block "refs/remotes/$1/HEAD を読めないため止めました。git remote set-head $1 -a で直してください"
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

# $1 のブランチが保護対象か ($2 は保護対象に加える、リモートの HEAD が指すブランチ)。
# 大文字小文字は区別しない (macOS の既定のファイルシステムでは、loose ref の Main と main が同じファイルになるため)
is_protected_branch() {
  local rc=1
  shopt -s nocasematch
  case $1 in
    main | master) rc=0 ;;
    *) [ -n "$2" ] && [[ $1 == "$2" ]] && rc=0 ;;
  esac
  shopt -u nocasematch
  return "$rc"
}

# $1 の ref が保護ブランチと表記まで一致するか (リモートにまだ無い最初の push を通してよいか)
is_exact_protected_ref() {
  case $1 in
    refs/heads/main | refs/heads/master) return 0 ;;
  esac
  [ -n "$2" ] && [ "$1" = "refs/heads/$2" ]
}

# 40 桁 (SHA-1) か 64 桁 (SHA-256) の 16 進か
is_sha() {
  case ${#1} in
    40 | 64) ;;
    *) return 1 ;;
  esac
  case $1 in
    *[!0123456789abcdef]*) return 1 ;;
  esac
}

# sha が 0 (ref が無い) か (is_sha で形を確かめた後に使う)
is_zero_sha() {
  case $1 in
    *[!0]*) return 1 ;;
    *) return 0 ;;
  esac
}

# pre-commit / pre-merge-commit / pre-applypatch: 保護ブランチ上で commit を作る操作を止める
check_commit_protection() {
  local head_ref rc remotes on_branch=0 branch default_branch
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

  remotes=$(git remote) || {
    gate_check_failed "git remote"
    return 1
  }
  [ -n "$remotes" ] || return 0

  # HEAD はブランチ以外 (refs/ 配下の任意の ref) も指せる。refs/HEADS/main のような表記ゆれもブランチとして扱う
  shopt -s nocasematch
  case $head_ref in
    refs/heads/?*) on_branch=1 ;;
  esac
  shopt -u nocasematch
  [ "$on_branch" -eq 1 ] || return 0
  branch=${head_ref:11}

  default_branch=$(remote_default_branch origin) || {
    gate_remote_head_broken origin
    return 1
  }
  if is_protected_branch "$branch" "$default_branch"; then
    gate_block "保護ブランチ ($branch) では commit できません。作業ブランチを作ってから commit してください (例: git switch -c fix-<内容>)"
    return 1
  fi
}

# pre-push: 標準入力の各行 (<local ref> <local sha> <remote ref> <remote sha>) を検査する
# $1 は push 先のリモート名 (URL を直接指定したときは URL)、$2 は push の入力
check_push_protection() {
  local remote=$1 rest=$2 default_branch blocked=0 rc line kind branch
  local local_ref local_sha remote_ref remote_sha
  local nl='
'
  default_branch=$(remote_default_branch "$remote") || {
    gate_remote_head_broken "$remote"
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
    # 空白で欄に分ける (glob の展開は止めておく)
    set -f
    # shellcheck disable=SC2086
    set -- $line
    set +f
    [ "$#" -gt 0 ] || continue
    if [ "$#" -ne 4 ] || ! is_sha "$2" || ! is_sha "$4"; then
      gate_block "pre-push の入力が想定外の形のため止めました ($line)"
      blocked=1
      continue
    fi
    local_ref=$1 local_sha=$2 remote_ref=$3 remote_sha=$4

    shopt -s nocasematch
    case $remote_ref in
      refs/tags/*) kind=tag ;;
      refs/heads/?*) kind=branch ;;
      *) kind=other ;;
    esac
    shopt -u nocasematch
    [ "$kind" != tag ] || continue

    # リモートに既にある保護ブランチは、更新も削除も止める。リモートにまだ無い最初の push (新規リポジトリ) は
    # 表記が完全に一致するときだけ通す (Main などは、大文字小文字を区別しないリモートで既存の main を上書きできるため)
    if [ "$kind" = branch ]; then
      branch=${remote_ref:11}
      if is_protected_branch "$branch" "$default_branch"; then
        if is_zero_sha "$remote_sha" && is_exact_protected_ref "$remote_ref" "$default_branch"; then
          continue
        fi
        gate_block "保護ブランチ ($branch) への push はできません ($remote_ref の作成・更新・削除)。作業ブランチを push して PR を作ってください"
        blocked=1
        continue
      fi
    fi

    # 新規作成 (remote sha が 0) と削除 (local sha が 0) 以外は、fast-forward でない更新 (force push) を止める
    if is_zero_sha "$local_sha" || is_zero_sha "$remote_sha"; then
      continue
    fi
    # push の転送は置換オブジェクトを使わないため、--no-replace-objects で生のオブジェクトと親子関係を判定する
    if ! git --no-replace-objects cat-file -e "$remote_sha" 2>/dev/null; then
      gate_block "リモートの $remote_ref ($remote_sha) が手元に無く、fast-forward か判定できません。git fetch してから push し直してください"
      blocked=1
      continue
    fi
    git --no-replace-objects merge-base --is-ancestor "$remote_sha" "$local_sha"
    rc=$?
    case $rc in
      0) ;;
      1)
        gate_block "fast-forward でない push (force push) はできません ($local_ref -> $remote_ref)。履歴を書き換えずに commit を足して push してください (main の変更は rebase ではなく git merge origin/main で取り込む)"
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
    pre-commit | pre-merge-commit | pre-applypatch | pre-push)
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
  pre-commit | pre-merge-commit | pre-applypatch)
    check_commit_protection || exit 1
    ;;
  pre-push)
    # 標準入力が閉じていると、下のコマンド置換のパイプが fd 0 になり、cat が自分の書き込み口を待って終わらないため先に確かめる
    if ! { true 3<&0; } 2>/dev/null; then
      gate_check_failed "標準入力が閉じている"
      exit 1
    fi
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
