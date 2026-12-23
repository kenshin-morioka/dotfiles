#!/usr/bin/env bash
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"

# macOS 標準の bash 3.2 でも動くよう連想配列は使わない
active_sections() {
  case "$1" in
    macos) echo " all macos " ;;
    linux) echo " all linux " ;;
    wsl) echo " all linux wsl " ;;
  esac
}

status=0
section=all
lineno=0
sections=()
dsts=()
while IFS= read -r line; do
  lineno=$((lineno + 1))
  if [[ "$line" =~ ^[[:space:]]*(#|$) ]]; then
    continue
  fi
  if [[ "$line" =~ ^\[([a-z]+)\]$ ]]; then
    section="${BASH_REMATCH[1]}"
    case "$section" in
      all | macos | linux | wsl) ;;
      *)
        echo "ERROR: symlinks.txt:$lineno 未知のセクションです: [$section]" >&2
        status=1
        ;;
    esac
    continue
  fi
  if [[ "$line" != *:* ]]; then
    echo "ERROR: symlinks.txt:$lineno '<リンク先>:<元>' の書式ではありません: $line" >&2
    status=1
    continue
  fi
  dst="${line%%:*}"
  src="${line#*:}"

  wildcard=0
  source_path="$src"
  if [ "${src##*/}" = "*" ]; then
    wildcard=1
    source_path="."
    if [[ "$src" == */* ]]; then
      source_path="${src%/*}"
    fi
  fi

  if [ "$wildcard" -eq 0 ]; then
    sections+=("$section")
    dsts+=("$dst")
  elif [ -d "$source_path" ]; then
    dst_parent=""
    if [[ "$dst" == */* ]]; then
      dst_parent="${dst%/*}/"
    fi
    for entry in "$source_path"/*; do
      [ -e "$entry" ] || continue
      sections+=("$section")
      dsts+=("${dst_parent}${entry##*/}")
    done
  fi

  case "$source_path" in
    agents | agents/*) continue ;; # submodule (CI では空)
  esac
  if git check-ignore -q --no-index "$source_path"; then
    continue
  fi
  if [ "$wildcard" -eq 1 ]; then
    if [ ! -d "$source_path" ]; then
      echo "ERROR: symlinks.txt:$lineno 末尾 * の元がディレクトリではありません (存在しない場合も含む): $source_path" >&2
      status=1
    fi
  elif [ ! -e "$source_path" ] && [ ! -L "$source_path" ]; then
    echo "ERROR: symlinks.txt:$lineno 元ファイルが存在しません: $source_path" >&2
    status=1
  fi
done <symlinks.txt

for platform in macos linux wsl; do
  active="$(active_sections "$platform")"
  duplicates="$(
    for i in "${!dsts[@]}"; do
      if [[ "$active" == *" ${sections[$i]} "* ]]; then
        echo "${dsts[$i]}"
      fi
    done | sort | uniq -d
  )"
  if [ -n "$duplicates" ]; then
    while IFS= read -r dup; do
      echo "ERROR: symlinks.txt のリンク先が重複しています ($platform): $dup" >&2
    done <<<"$duplicates"
    status=1
  fi
done

exit "$status"
