#!/usr/bin/env bash
# キーバインド定義 (nvim / WezTerm / tmux) を staged で変更したのに docs/CHEATSHEET.md が staged でなければエラーにする。
# staged の変更だけを見るため、CI の `pre-commit run --all-files` (staged なし) では常に通る。
# キーバインドに関係しない変更は `SKIP=cheatsheet-sync git commit ...` で通す
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"

CHEATSHEET=docs/CHEATSHEET.md

# 変更行 (diff の + / - 行) がキーバインドに関係するか見る正規表現。空ならファイルの変更をすべて対象にする
keybind_pattern() {
  case "$1" in
    nvim/lua/keybinds.lua | wezterm/keybinds.lua) echo "" ;;
    nvim/lua/extensions/*.lua) echo 'keymap|keys|mapping|(^|[^[:alnum:]_])map\(|<leader>|<Plug>|<[CMSD]-' ;;
    wezterm/wezterm.lua) echo 'leader|keys' ;;
    tmux/tmux.conf) echo '^[+-][[:space:]]*(un)?bind|prefix' ;;
    *) return 1 ;;
  esac
}

staged="$(git diff --cached --name-only --diff-filter=ACDMR)"

if grep -qxF "$CHEATSHEET" <<<"$staged"; then
  exit 0
fi

changed=()
while IFS= read -r file; do
  [ -n "$file" ] || continue
  pattern="$(keybind_pattern "$file")" || continue
  lines="$(git diff --cached -U0 -- "$file" | grep -E '^[+-]' | grep -vE '^(\+\+\+|---)' || true)"
  if [ -z "$pattern" ] || grep -qE "$pattern" <<<"$lines"; then
    changed+=("$file")
  fi
done <<<"$staged"

if [ "${#changed[@]}" -gt 0 ]; then
  echo "ERROR: キーバインド定義を変更していますが $CHEATSHEET が更新されていません:" >&2
  printf '  %s\n' "${changed[@]}" >&2
  echo "$CHEATSHEET を更新して stage してください。キーバインドに関係しない変更なら SKIP=cheatsheet-sync git commit ... で通せます" >&2
  exit 1
fi
