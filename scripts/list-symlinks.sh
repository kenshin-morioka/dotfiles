#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

case "$("$root/scripts/platform.sh")" in
  macos) active=" all macos " ;;
  linux) active=" all linux " ;;
  wsl) active=" all linux wsl " ;;
esac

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
