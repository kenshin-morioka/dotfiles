#!/usr/bin/env bash
set -euo pipefail
MISE_PROJECT_ROOT="${MISE_PROJECT_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
echo "❌ シンボリックリンクを削除中..."
"$MISE_PROJECT_ROOT/scripts/list-symlinks.sh" | while IFS=: read -r dst src; do
  dst="$HOME/$dst"
  src="$MISE_PROJECT_ROOT/$src"
  # ツールが生成したローカル専用エントリや手動管理のリンクは残す
  if [ "${dst##*/}" = "*" ]; then
    dst_dir="${dst%/*}"
    src_dir="${src%/*}"
    [ -d "$dst_dir" ] || continue
    for entry in "$dst_dir"/*; do
      [ -L "$entry" ] || continue
      target="$src_dir/${entry##*/}"
      if [ "$(readlink "$entry")" = "$target" ] || [ "$entry" -ef "$target" ]; then
        rm "$entry"
        echo "  リンク削除: $entry"
      fi
    done
    continue
  fi
  if [ -L "$dst" ]; then
    rm "$dst"
    echo "  リンク削除: $dst"
  fi
done
