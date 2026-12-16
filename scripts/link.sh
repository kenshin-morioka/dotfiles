#!/usr/bin/env bash
# symlinks.txt の定義どおりにシンボリックリンクを作成する。既存の実ファイル・実ディレクトリは退避する
set -euo pipefail
# mise を介さず直接実行されたときは、このファイルの位置からリポジトリのルートを求める
MISE_PROJECT_ROOT="${MISE_PROJECT_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
echo "🔗 シンボリックリンクを作成中..."
# 既存の実ファイル・実ディレクトリの退避先。リンク先と同じ場所に置くと、スキルのディレクトリ等では
# 退避物が別のスキルとして読み込まれるため、ツールがスキャンしない XDG state 配下に置く
backup_root="${XDG_STATE_HOME:-$HOME/.local/state}/dotfiles/backup/$(date +%Y%m%d%H%M%S)"
link_one() {
  local src="$1" dst="$2"
  if [ -e "$dst" ] && [ ! -L "$dst" ]; then
    local backup="$backup_root/${dst#"$HOME"/}" n=1
    # 同じ秒に再実行しても既存の退避物を上書き・入れ子にしないよう、重複したら連番を付ける
    while [ -e "$backup" ] || [ -L "$backup" ]; do
      backup="$backup_root/${dst#"$HOME"/}.$n"
      n=$((n + 1))
    done
    # 退避物 (~/.ssh/config など) を他のユーザーから読めないよう、新規に作るディレクトリは 700 にする
    (umask 077 && mkdir -p "$(dirname "$backup")")
    mv "$dst" "$backup"
    echo "  📦 既存の $dst を $backup に退避しました"
  fi
  mkdir -p "$(dirname "$dst")"
  ln -snf "$src" "$dst"
  echo "  リンク作成: $dst -> $src"
}
# 実行中のプラットフォームに該当する行だけを対象にする (scripts/list-symlinks.sh)
"$MISE_PROJECT_ROOT/scripts/list-symlinks.sh" | while IFS=: read -r dst src; do
  dst="$HOME/$dst"
  src="$MISE_PROJECT_ROOT/$src"
  # 末尾 `*` は配下のエントリを個別にリンクする (symlinks.txt 冒頭のコメント参照)
  if [ "${src##*/}" = "*" ]; then
    src_dir="${src%/*}"
    dst_dir="${dst%/*}"
    if [ ! -d "$src_dir" ]; then
      echo "  skip: $src_dir (not found)"
      continue
    fi
    for entry in "$src_dir"/*; do
      [ -e "$entry" ] || continue
      link_one "$entry" "$dst_dir/${entry##*/}"
    done
    continue
  fi
  if [ ! -e "$src" ]; then
    echo "  skip: $src (not found)"
    continue
  fi
  link_one "$src" "$dst"
done
# 旧構成の ~/.claude.json のリンクは、Claude Code の実行中に差し替えないよう案内だけ出す (claude-json-migrate 参照)
if [ -L "$HOME/.claude.json" ] && { [ "$(readlink "$HOME/.claude.json")" = "$MISE_PROJECT_ROOT/claude.json" ] || [ "$HOME/.claude.json" -ef "$MISE_PROJECT_ROOT/claude.json" ]; }; then
  echo "⚠️  ~/.claude.json がリポジトリの claude.json へのリンクのままです。Claude Code をすべて終了 (Chrome 拡張を使う場合は Chrome も終了) してから mise run claude-json-migrate を実行してください" >&2
fi
