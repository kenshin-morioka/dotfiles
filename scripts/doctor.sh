#!/usr/bin/env bash
set -euo pipefail
export LC_ALL=C

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

# ツール自身が管理する同期先・退避ディレクトリのみ例外にし、個別導入された管理外スキルは引き続き表示する
known_exceptions=(
  ".claude/skills/synced" # Claude Code が管理する実ディレクトリ (AGENTS.md 参照)
  ".agents/skills/synced" # ツールが管理するスキル同期先ディレクトリ
  ".claude/skills/.trash" # ツールがスキル削除時に退避するディレクトリ
  ".agents/skills/.trash" # 同上
)

problems=0
unmanaged=0
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

is_known_exception() {
  local rel="$1" e
  for e in "${known_exceptions[@]}"; do
    [ "$e" = "$rel" ] && return 0
  done
  return 1
}

report_problem() {
  echo "  NG: $*"
  problems=$((problems + 1))
}

report_unmanaged() {
  echo "  管理外: $*"
  unmanaged=$((unmanaged + 1))
}

check_link() {
  local dst="$1" src="$2"
  if [ -L "$dst" ]; then
    local actual
    actual="$(readlink "$dst")"
    [ "$actual" = "$src" ] || [ "$dst" -ef "$src" ] || report_problem "$dst は別の場所を指しています ($actual、期待: $src)"
  elif [ -e "$dst" ]; then
    report_problem "$dst は実ファイル/実ディレクトリです (リンクではありません)"
  else
    report_problem "$dst のリンクがありません (期待: $src)"
  fi
}

# link は `"$src_dir"/*` でリンクするため、管理対象の側は隠しファイルを含めない
list_entry_names() {
  local dir="$1" p
  local patterns=("$dir"/*)
  [ "${2:-}" = all ] && patterns+=("$dir"/.[!.]* "$dir"/..?*)
  for p in "${patterns[@]}"; do
    { [ -e "$p" ] || [ -L "$p" ]; } || continue
    echo "${p##*/}"
  done
}

echo "🩺 リンク状態を点検中..."
# root はこのスクリプトの場所から決まる。リンク先と別のチェックアウト (worktree) で実行すると全リンクが「別の場所」になるため警告する
if [ "$(git -C "$root" rev-parse --git-dir 2>/dev/null || true)" != "$(git -C "$root" rev-parse --git-common-dir 2>/dev/null || true)" ]; then
  echo "  注意: $root は git worktree です。リンク先が別のチェックアウトを指していると、全リンクが NG になります" >&2
fi
# list-symlinks.sh の失敗 (未知のセクション等) をプロセス置換の中で見逃さないよう、いったんファイルに出力して終了ステータスを確認する
if ! "$root/scripts/list-symlinks.sh" >"$tmp/links"; then
  echo "❌ symlinks.txt を読み込めませんでした。点検を中止します"
  exit 1
fi
echo "[1] symlinks.txt どおりにリンクされているか"
groups_file="$tmp/groups"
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
done <"$tmp/links"
[ "$problems" -gt 0 ] || echo "  OK"

echo "[2] ワイルドカード行のリンク先にある管理外のエントリ (情報。終了コードには影響しません)"
before=$unmanaged
while IFS=$'\t' read -r src_dir dst_dir rel_dir; do
  [ -d "$dst_dir" ] || continue
  list_entry_names "$src_dir" | sort >"$tmp/managed"
  list_entry_names "$dst_dir" all | sort >"$tmp/present"
  while IFS= read -r name; do
    is_known_exception "$rel_dir/$name" && continue
    if [ -L "$dst_dir/$name" ]; then
      report_unmanaged "$dst_dir/$name (リンク -> $(readlink "$dst_dir/$name"))"
    else
      report_unmanaged "$dst_dir/$name"
    fi
  done < <(comm -13 "$tmp/managed" "$tmp/present")
done <"$groups_file"
[ "$unmanaged" -gt "$before" ] || echo "  OK"

if [ "$unmanaged" -gt 0 ]; then
  echo "ℹ️  管理外のエントリが $unmanaged 件あります (情報のみ)"
fi
if [ "$problems" -gt 0 ]; then
  echo "❌ $problems 件の問題があります"
  exit 1
fi
echo "✅ 問題ありません"
