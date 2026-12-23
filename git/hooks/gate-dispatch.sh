#!/bin/bash -p
# shebang の -p (privileged mode) で、BASH_ENV / ENV のファイルと、環境から渡された関数・SHELLOPTS を読ませない
# (hook を即 0 で終わらせたり、git などを関数で差し替えたりさせないため)
# このゲートでは防げない操作:
# - リポジトリが自前の core.hooksPath を設定している (husky 等)
# - ~/.config/git/gate.gitconfig へのリンクが無い (include が無視される)
# - --no-verify (git commit -n を含む)、git -c core.hooksPath=... での実行
# - git の設定を差し替える環境変数 (HOME、GIT_CONFIG_GLOBAL、GIT_CONFIG_COUNT / GIT_CONFIG_KEY_<n> /
#   GIT_CONFIG_VALUE_<n>、GIT_CONFIG_PARAMETERS)。エージェントによる差し替えは、エージェント側の hook で止める (agents の PR #83)
# - git send-pack (pre-push を通らない)
# - GitHub 上の操作 (gh api での ref の更新、Web UI)
# その時点では防げない操作:
# - commit を作る hook を通らない操作 (fast-forward の merge、cherry-pick、revert、rebase) は push の時点で止まる
# - URL を直接指定した push ではリモート名が無いため、main / master 以外の既定ブランチ (origin/HEAD の指すもの) は守らない

hook_name=$(basename "$0")

# macOS の readlink は -f 非対応のため symlink を 1 つずつ辿る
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

print_gate_error() {
  echo "共通ゲート: $*" >&2
}

print_protection_check_failure() {
  print_gate_error "保護ブランチの判定に失敗したため止めました ($*)"
}

print_broken_remote_head() {
  print_gate_error "refs/remotes/$1/HEAD を読めないため止めました。git remote set-head $1 -a で直してください"
}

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

is_exact_protected_ref() {
  case $1 in
    refs/heads/main | refs/heads/master) return 0 ;;
  esac
  [ -n "$2" ] && [ "$1" = "refs/heads/$2" ]
}

is_sha() {
  case ${#1} in
    40 | 64) ;;
    *) return 1 ;;
  esac
  case $1 in
    *[!0123456789abcdef]*) return 1 ;;
  esac
}

is_zero_sha() {
  case $1 in
    *[!0]*) return 1 ;;
    *) return 0 ;;
  esac
}

check_commit_protection() {
  local head_ref rc remotes on_branch=0 branch default_branch
  head_ref=$(git symbolic-ref -q HEAD)
  rc=$?
  case $rc in
    0) ;;
    1) return 0 ;; # detached HEAD
    *)
      print_protection_check_failure "git symbolic-ref HEAD"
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
      print_protection_check_failure "git rev-parse $head_ref"
      return 1
      ;;
  esac

  remotes=$(git remote) || {
    print_protection_check_failure "git remote"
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
    print_broken_remote_head origin
    return 1
  }
  if is_protected_branch "$branch" "$default_branch"; then
    print_gate_error "保護ブランチ ($branch) では commit できません。作業ブランチを作ってから commit してください (例: git switch -c fix-<内容>)"
    return 1
  fi
}

check_push_protection() {
  local remote=$1 remaining_lines=$2 default_branch blocked=0 rc line ref_kind branch
  local local_ref local_sha remote_ref remote_sha
  local nl='
'
  default_branch=$(remote_default_branch "$remote") || {
    print_broken_remote_head "$remote"
    return 1
  }

  # 1 行ずつ処理する。here document は bash 3.2 だと一時ファイルを使い、作れないと検査が黙って飛ぶため使わない
  while [ -n "$remaining_lines" ]; do
    line=${remaining_lines%%"$nl"*}
    if [ "$line" = "$remaining_lines" ]; then
      remaining_lines=
    else
      remaining_lines=${remaining_lines#*"$nl"}
    fi
    set -f
    # shellcheck disable=SC2086
    set -- $line
    set +f
    [ "$#" -gt 0 ] || continue
    if [ "$#" -ne 4 ] || ! is_sha "$2" || ! is_sha "$4"; then
      print_gate_error "pre-push の入力が想定外の形のため止めました ($line)"
      blocked=1
      continue
    fi
    local_ref=$1 local_sha=$2 remote_ref=$3 remote_sha=$4

    shopt -s nocasematch
    case $remote_ref in
      refs/tags/*) ref_kind=tag ;;
      refs/heads/?*) ref_kind=branch ;;
      *) ref_kind=other ;;
    esac
    shopt -u nocasematch
    [ "$ref_kind" != tag ] || continue

    # リモートに既にある保護ブランチは、更新も削除も止める。リモートにまだ無い最初の push (新規リポジトリ) は
    # 表記が完全に一致するときだけ通す (Main などは、大文字小文字を区別しないリモートで既存の main を上書きできるため)
    if [ "$ref_kind" = branch ]; then
      branch=${remote_ref:11}
      if is_protected_branch "$branch" "$default_branch"; then
        if is_zero_sha "$remote_sha" && is_exact_protected_ref "$remote_ref" "$default_branch"; then
          continue
        fi
        print_gate_error "保護ブランチ ($branch) への push はできません ($remote_ref の作成・更新・削除)。作業ブランチを push して PR を作ってください"
        blocked=1
        continue
      fi
    fi

    if is_zero_sha "$local_sha" || is_zero_sha "$remote_sha"; then
      continue
    fi
    # push の転送は置換オブジェクトを使わないため、--no-replace-objects で生のオブジェクトと親子関係を判定する
    if ! git --no-replace-objects cat-file -e "$remote_sha" 2>/dev/null; then
      print_gate_error "リモートの $remote_ref ($remote_sha) が手元に無く、fast-forward か判定できません。git fetch してから push し直してください"
      blocked=1
      continue
    fi
    git --no-replace-objects merge-base --is-ancestor "$remote_sha" "$local_sha"
    rc=$?
    case $rc in
      0) ;;
      1)
        print_gate_error "fast-forward でない push (force push) はできません ($local_ref -> $remote_ref)。履歴を書き換えずに commit を足して push してください (main の変更は rebase ではなく git merge origin/main で取り込む)"
        blocked=1
        ;;
      *)
        print_protection_check_failure "git merge-base --is-ancestor $remote_sha $local_sha"
        blocked=1
        ;;
    esac
  done

  [ "$blocked" -eq 0 ]
}

common_dir=$(git rev-parse --git-common-dir 2>/dev/null) || {
  case $hook_name in
    pre-commit | pre-merge-commit | pre-applypatch | pre-push)
      print_protection_check_failure "git rev-parse --git-common-dir"
      exit 1
      ;;
  esac
  exit 0
}
case $common_dir in
  /*) ;;
  *) common_dir="$PWD/$common_dir" ;;
esac

# エージェントが環境変数 1 つでゲートを外せないよう、この判定は opt-out の対象にしない
case $hook_name in
  pre-commit | pre-merge-commit | pre-applypatch)
    check_commit_protection || exit 1
    ;;
  pre-push)
    # 標準入力が閉じていると、下のコマンド置換のパイプが fd 0 になり、cat が自分の書き込み口を待って終わらないため先に確かめる
    if ! { true 3<&0; } 2>/dev/null; then
      print_protection_check_failure "標準入力が閉じている"
      exit 1
    fi
    # 標準入力はリポジトリ固有の pre-push hook にも同じ内容で渡すため、末尾の改行まで保ったまま読み切る
    push_input=$(cat && echo x) || {
      print_protection_check_failure "標準入力の読み込み"
      exit 1
    }
    push_input=${push_input%x}
    check_push_protection "${1:-}" "$push_input" || exit 1
    ;;
esac

status=0
chained=0

# core.hooksPath を設定すると git は .git/hooks を見なくなるため、連鎖しないとリポジトリ固有の hook が無言で止まる
local_hook="$common_dir/hooks/$hook_name"
if [ -x "$local_hook" ]; then
  chained=1
  if [ "$hook_name" = "pre-push" ]; then
    printf '%s' "$push_input" | "$local_hook" "$@" || status=$?
  else
    "$local_hook" "$@" || status=$?
  fi
fi

if [ "$hook_name" != "pre-commit" ]; then
  exit "$status"
fi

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

skip_ids=${SKIP:-}
for tool in typos shellcheck; do
  command -v "$tool" >/dev/null 2>&1 || skip_ids="${skip_ids:+$skip_ids,}$tool"
done

(cd "$repo_root" && SKIP=$skip_ids GLOBAL_GATE_HOME=$gate_home pre-commit run --config "$gate_home/pre-commit-global.yaml") || status=$?

exit "$status"
