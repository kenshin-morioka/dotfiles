#!/usr/bin/env bash
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"

CHEATSHEET=docs/CHEATSHEET.md

keybind_pattern() {
  case "$1" in
    nvim/lua/keybinds.lua | wezterm/keybinds.lua) echo "" ;;
    nvim/lua/extensions/*.lua) echo 'keymap|keys|mapping|(^|[^[:alnum:]_])map\(|<leader>|<Plug>|<[CMSD]-' ;;
    wezterm/wezterm.lua) echo 'leader|keys|key_tables|disable_default_key_bindings' ;;
    tmux/tmux.conf) echo '^[+-][[:space:]]*((un)?bind|if-shell.*bind)|prefix' ;;
    *) return 1 ;;
  esac
}

if [ -n "${PRE_COMMIT_FROM_REF:-}" ] && [ -n "${PRE_COMMIT_TO_REF:-}" ]; then
  # 3 点 (merge-base からの差分) にして、比較元が進んでいても PR 自身の変更だけを見る (pre-commit が --from-ref / --to-ref のファイル一覧を取る方法と同じ)
  diff_args=("$PRE_COMMIT_FROM_REF...$PRE_COMMIT_TO_REF")
else
  diff_args=(--cached)
fi

updated_files="$(git diff --name-only --diff-filter=ACMR "${diff_args[@]}")"
if grep -qxF "$CHEATSHEET" <<<"$updated_files"; then
  exit 0
fi

# リネームは削除 + 追加として見る (リネーム元が監視対象のとき見落とさないため)
changed_files="$(git diff --no-renames --name-only --diff-filter=ACDMR "${diff_args[@]}")"

changed_keybind_files=()
while IFS= read -r file; do
  [ -n "$file" ] || continue
  pattern="$(keybind_pattern "$file")" || continue
  changed_lines="$(git diff --no-renames -U0 "${diff_args[@]}" -- "$file" | grep -E '^[+-]' | grep -vE '^(\+\+\+|---)' || true)"
  if [ -z "$pattern" ] || grep -qE "$pattern" <<<"$changed_lines"; then
    changed_keybind_files+=("$file")
  fi
done <<<"$changed_files"

if [ "${#changed_keybind_files[@]}" -gt 0 ]; then
  echo "ERROR: キーバインド定義を変更していますが $CHEATSHEET が更新されていません:" >&2
  printf '  %s\n' "${changed_keybind_files[@]}" >&2
  echo "$CHEATSHEET を更新して stage してください。キーバインドに関係しない変更なら SKIP=cheatsheet-sync git commit ... で通せます (CI では PR に skip-cheatsheet-sync ラベルを付ける)" >&2
  exit 1
fi
