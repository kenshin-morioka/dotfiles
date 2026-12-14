#!/usr/bin/env bash
# symlinks.txt どおりにリンクされているかを読み取り専用で点検する (何も変更しない)。報告するもの:
#   1. 定義どおりにリンクされていないもの (リンクが無い / 別の場所を指している / 実ファイルになっている)
#   2. ワイルドカード行 (末尾 `*`) のリンク先ディレクトリにある、dotfiles 管理外のエントリ
#   3. 同じ元を指すワイルドカード行のリンク先ディレクトリ間で、見えるエントリの差
# 問題が無ければ終了コード 0、あれば 1
set -euo pipefail
export LC_ALL=C

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

# 管理外として報告しない既知のエントリ ($HOME からの相対パス)
known_exceptions=(
  ".claude/skills/synced" # Claude Code が管理する実ディレクトリ (AGENTS.md 参照)
)

problems=0
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

is_known() {
  local rel="$1" e
  for e in "${known_exceptions[@]}"; do
    [ "$e" = "$rel" ] && return 0
  done
  return 1
}

report() {
  echo "  NG: $*"
  problems=$((problems + 1))
}

# $1=実際のリンク先パス $2=期待する元。定義どおりなら何も出力しない
check_link() {
  local dst="$1" src="$2"
  if [ -L "$dst" ]; then
    local actual
    actual="$(readlink "$dst")"
    [ "$actual" = "$src" ] || report "$dst は別の場所を指しています ($actual、期待: $src)"
  elif [ -e "$dst" ]; then
    report "$dst は実ファイル/実ディレクトリです (リンクではありません)"
  else
    report "$dst のリンクがありません (期待: $src)"
  fi
}

# ディレクトリ直下の全エントリ名 (隠しファイル・壊れたリンクを含む) を 1 行ずつ出力
list_names() {
  local dir="$1" p
  for p in "$dir"/* "$dir"/.[!.]* "$dir"/..?*; do
    { [ -e "$p" ] || [ -L "$p" ]; } || continue
    echo "${p##*/}"
  done
}

echo "🩺 リンク状態を点検中..."
echo "[1] symlinks.txt どおりにリンクされているか"
groups_file="$tmp/groups" # <元ディレクトリ>\t<リンク先ディレクトリ> (ワイルドカード行のみ)
: >"$groups_file"
while IFS=: read -r dst src; do
  rel="$dst"
  dst="$HOME/$dst"
  src="$root/$src"
  if [ "${src##*/}" = "*" ]; then
    src_dir="${src%/*}"
    dst_dir="${dst%/*}"
    if [ ! -d "$src_dir" ]; then
      echo "  skip: $src_dir (not found)"
      continue
    fi
    printf '%s\t%s\t%s\n' "$src_dir" "$dst_dir" "${rel%/*}" >>"$groups_file"
    for entry in "$src_dir"/*; do
      [ -e "$entry" ] || continue
      check_link "$dst_dir/${entry##*/}" "$entry"
    done
    continue
  fi
  if [ ! -e "$src" ]; then
    echo "  skip: $src (not found)"
    continue
  fi
  check_link "$dst" "$src"
done < <("$root/scripts/list-symlinks.sh")
[ "$problems" -gt 0 ] || echo "  OK"

echo "[2] ワイルドカード行のリンク先にある管理外のエントリ"
before=$problems
while IFS=$'\t' read -r src_dir dst_dir rel_dir; do
  [ -d "$dst_dir" ] || continue
  list_names "$src_dir" | sort >"$tmp/managed"
  list_names "$dst_dir" | sort >"$tmp/present"
  while IFS= read -r name; do
    is_known "$rel_dir/$name" && continue
    if [ -L "$dst_dir/$name" ]; then
      report "$dst_dir/$name (リンク -> $(readlink "$dst_dir/$name"))"
    else
      report "$dst_dir/$name"
    fi
  done < <(comm -13 "$tmp/managed" "$tmp/present")
done <"$groups_file"
[ "$problems" -gt "$before" ] || echo "  OK"

echo "[3] 同じ元を指すリンク先ディレクトリ間の差 (見えるエントリのみ)"
before=$problems
while IFS= read -r src_dir; do
  dirs=()
  rels=()
  while IFS=$'\t' read -r d r; do
    [ -d "$d" ] || continue
    dirs+=("$d")
    rels+=("$r")
  done < <(awk -F'\t' -v s="$src_dir" '$1 == s { print $2 "\t" $3 }' "$groups_file")
  [ "${#dirs[@]}" -ge 2 ] || continue
  # 各ディレクトリで実際に参照できる (壊れていない) エントリ名。既知の例外は差に含めない
  : >"$tmp/all"
  for i in "${!dirs[@]}"; do
    : >"$tmp/visible.$i"
    while IFS= read -r name; do
      [ -e "${dirs[$i]}/$name" ] || continue
      is_known "${rels[$i]}/$name" && continue
      echo "$name" >>"$tmp/visible.$i"
    done < <(list_names "${dirs[$i]}")
    sort -o "$tmp/visible.$i" "$tmp/visible.$i"
    cat "$tmp/visible.$i" >>"$tmp/all"
  done
  while IFS= read -r name; do
    have=()
    lack=()
    for i in "${!dirs[@]}"; do
      if grep -qxF -- "$name" "$tmp/visible.$i"; then have+=("${dirs[$i]}"); else lack+=("${dirs[$i]}"); fi
    done
    [ "${#lack[@]}" -gt 0 ] || continue
    report "$name は ${have[*]} にあり、${lack[*]} にはありません"
  done < <(sort -u "$tmp/all")
done < <(cut -f1 "$groups_file" | sort -u)
[ "$problems" -gt "$before" ] || echo "  OK"

if [ "$problems" -gt 0 ]; then
  echo "❌ $problems 件の問題があります"
  exit 1
fi
echo "✅ 問題ありません"
