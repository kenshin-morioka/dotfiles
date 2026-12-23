#!/usr/bin/env bash
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"

NEVER_TRACK=(
  claude.json
  'claude.json.tmp.*' # Claude Code がアトミック書き込みで作る一時ファイル
  git/.gitconfig.local
  git/.gitconfig.work
  zsh/.zshrc.local
)

status=0
for pattern in "${NEVER_TRACK[@]}"; do
  # git check-ignore はパスしか受け取らないため、`*` を具体的な文字列に置き換えて確かめる
  if ! git check-ignore -q --no-index "${pattern//\*/0}"; then
    echo "ERROR: $pattern が .gitignore に含まれていません" >&2
    status=1
  fi
  while IFS= read -r path; do
    [ -n "$path" ] || continue
    echo "ERROR: $path が追跡されています (git rm --cached $path で外してください)" >&2
    status=1
  done < <(git ls-files --cached -- ":(glob)$pattern")
done

exit "$status"
