#!/usr/bin/env bash
# symlinks.txt の定義で作成したシンボリックリンクを削除する
set -euo pipefail
# mise を介さず直接実行されたときは、このファイルの位置からリポジトリのルートを求める
MISE_PROJECT_ROOT="${MISE_PROJECT_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
echo "❌ シンボリックリンクを削除中..."
# 実行中のプラットフォームに該当する行だけを対象にする (scripts/list-symlinks.sh)
"$MISE_PROJECT_ROOT/scripts/list-symlinks.sh" | while IFS=: read -r dst src; do
  dst="$HOME/$dst"
  src="$MISE_PROJECT_ROOT/$src"
  # 末尾 `*` の行はリンク先ディレクトリ内のうち、その行の元ディレクトリ配下の同名エントリを指すリンクだけを削除する
  # (ツールが生成したローカル専用エントリや手動管理のリンクは残す)
  if [ "${dst##*/}" = "*" ]; then
    dst_dir="${dst%/*}"
    src_dir="${src%/*}"
    [ -d "$dst_dir" ] || continue
    for entry in "$dst_dir"/*; do
      [ -L "$entry" ] || continue
      # doctor.sh と同じく、同じ実体を指す別表記のリンク (相対パス等) も削除対象にする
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
