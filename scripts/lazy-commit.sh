#!/usr/bin/env bash
# nvim/lazy-lock.json の変更だけをコミットして PR を作成する
set -euo pipefail
# mise を介さず直接実行されたときは、このファイルの位置からリポジトリのルートを求める
MISE_PROJECT_ROOT="${MISE_PROJECT_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
cd "$MISE_PROJECT_ROOT"
other_changes=$(git status --porcelain --ignore-submodules | grep -v 'nvim/lazy-lock.json' || true)
if [ -n "$other_changes" ]; then
  echo "❌ lazy-lock.json 以外の変更があります:"
  echo "$other_changes"
  exit 1
fi
if git diff --quiet -- nvim/lazy-lock.json && git diff --cached --quiet -- nvim/lazy-lock.json; then
  echo "✅ lazy-lock.json に変更なし"
  exit 0
fi
owner=$(git remote get-url origin | sed -E 's#^.*github\.com[:/]([^/]+)/.*$#\1#')
GH_TOKEN=$(gh auth token --user "$owner")
export GH_TOKEN
branch="chore-lazy-update-$(date +%Y%m%d-%H%M%S)"
pr_args=(--base main --head "$branch" --title "lazy update" --body "nvim/lazy-lock.json を更新する")
on_error() {
  git switch main
  if [ -n "$(git log --oneline "main..$branch")" ]; then
    echo "❌ PR の作成まで完了しませんでした。コミットは $branch に残っています。main で次を実行して再開してください:"
    printf '  git push -u origin %q\n' "$branch"
    # shellcheck disable=SC2016  # 再開用のコマンドをそのまま表示するため、展開しない
    printf '  GH_TOKEN=$(gh auth token --user %q) gh pr create' "$owner"
    printf ' %q' "${pr_args[@]}"
    echo
  else
    git branch -D "$branch"
    echo "❌ コミット前に失敗しました。lazy-lock.json の変更は main に残っています。原因を直して再実行してください"
  fi
}
git switch -c "$branch"
trap on_error ERR
git commit --only -m "lazy update" -- nvim/lazy-lock.json
git push -u origin "$branch"
gh pr create "${pr_args[@]}"
trap - ERR
git switch main
echo "✅ lazy update の PR を作成しました"
