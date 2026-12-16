#!/usr/bin/env bash
# キーバインド定義 (nvim / WezTerm / tmux) を変更したのに docs/CHEATSHEET.md が更新されていなければエラーにする。
# 通常は staged の変更を見る。pre-commit に --from-ref / --to-ref が渡されたとき (CI の PR 検査) は、その 2 つの ref の merge-base からの差分 (A...B) を見る。
# キーバインドに関係しない変更は `SKIP=cheatsheet-sync git commit ...` で通す。CI の PR では skip-cheatsheet-sync ラベルでこの検査を飛ばす (pre-commit.yml)
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"

CHEATSHEET=docs/CHEATSHEET.md

# 変更行 (diff の + / - 行) がキーバインドに関係するか見る正規表現。空ならファイルの変更をすべて対象にする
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

# CHEATSHEET の削除は更新として扱わない (追加・変更・リネームだけを見る)
updated="$(git diff --name-only --diff-filter=ACMR "${diff_args[@]}")"
if grep -qxF "$CHEATSHEET" <<<"$updated"; then
  exit 0
fi

# リネームは削除 + 追加として見る (リネーム元が監視対象のとき見落とさないため)
staged="$(git diff --no-renames --name-only --diff-filter=ACDMR "${diff_args[@]}")"

changed=()
while IFS= read -r file; do
  [ -n "$file" ] || continue
  pattern="$(keybind_pattern "$file")" || continue
  lines="$(git diff --no-renames -U0 "${diff_args[@]}" -- "$file" | grep -E '^[+-]' | grep -vE '^(\+\+\+|---)' || true)"
  if [ -z "$pattern" ] || grep -qE "$pattern" <<<"$lines"; then
    changed+=("$file")
  fi
done <<<"$staged"

if [ "${#changed[@]}" -gt 0 ]; then
  echo "ERROR: キーバインド定義を変更していますが $CHEATSHEET が更新されていません:" >&2
  printf '  %s\n' "${changed[@]}" >&2
  echo "$CHEATSHEET を更新して stage してください。キーバインドに関係しない変更なら SKIP=cheatsheet-sync git commit ... で通せます (CI では PR に skip-cheatsheet-sync ラベルを付ける)" >&2
  exit 1
fi
