#!/usr/bin/env bash
# symlinks.txt の整合性を検査する (書式は symlinks.txt 冒頭のコメントを参照)
# - 元ファイルが存在しない行はエラー (.gitignore 対象と submodule agents/ 配下は CI で取得されないため除く)
# - 同じプラットフォームで有効になる行のリンク先が重複していたらエラー (末尾 `*` の行は配下を展開した名前で比較する)
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"

# プラットフォームごとに有効なセクション (scripts/list-symlinks.sh と同じ対応)。macOS 標準の bash 3.2 でも動くよう連想配列は使わない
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

  # 末尾 `*` は配下を個別にリンクする行なので、親ディレクトリの存在を見る。リンク先も展開後の名前で重複を判定する
  wildcard=0
  check="$src"
  if [ "${src##*/}" = "*" ]; then
    wildcard=1
    check="${src%/*}"
  fi

  registered=0
  if [ "$wildcard" -eq 1 ] && [ -d "$check" ]; then
    # リンク先にスラッシュが無い (ホーム直下) ときは親が空になる
    dst_parent=""
    if [[ "$dst" == */* ]]; then
      dst_parent="${dst%/*}/"
    fi
    for entry in "$check"/*; do
      [ -e "$entry" ] || continue
      sections+=("$section")
      dsts+=("${dst_parent}${entry##*/}")
      registered=1
    done
  fi
  if [ "$registered" -eq 0 ]; then
    sections+=("$section")
    dsts+=("$dst")
  fi

  case "$check" in
    agents | agents/*) continue ;; # submodule (CI では空)
  esac
  if git check-ignore -q --no-index "$check"; then
    continue
  fi
  if [ "$wildcard" -eq 1 ]; then
    # mise run link は親がディレクトリでなければ skip する
    if [ ! -d "$check" ]; then
      echo "ERROR: symlinks.txt:$lineno 末尾 * の元がディレクトリではありません (存在しない場合も含む): $check" >&2
      status=1
    fi
  elif [ ! -e "$check" ] && [ ! -L "$check" ]; then
    echo "ERROR: symlinks.txt:$lineno 元ファイルが存在しません: $check" >&2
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
