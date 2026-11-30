#!/usr/bin/env bash
# symlinks.txt のうち、実行中のプラットフォームに該当する行 (<リンク先>:<元ファイル>) だけを出力する。
# セクション見出し ([all] [macos] [linux] [wsl]) の書式は symlinks.txt 冒頭のコメントを参照
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

# linux は WSL を含む (WSL は Linux の一種) ため、wsl では linux セクションも有効にする
case "$("$root/scripts/platform.sh")" in
  macos) active=" all macos " ;;
  linux) active=" all linux " ;;
  wsl) active=" all linux wsl " ;;
esac

# 見出しが無い先頭部分は all として扱う
section=all
while IFS= read -r line; do
  if [[ "$line" =~ ^[[:space:]]*(#|$) ]]; then
    continue
  fi
  if [[ "$line" =~ ^\[([a-z]+)\]$ ]]; then
    section="${BASH_REMATCH[1]}"
    case "$section" in
      all | macos | linux | wsl) ;;
      *)
        echo "symlinks.txt に未知のセクションがあります: [$section]" >&2
        exit 1
        ;;
    esac
    continue
  fi
  if [[ "$active" == *" $section "* ]]; then
    echo "$line"
  fi
done <"$root/symlinks.txt"
