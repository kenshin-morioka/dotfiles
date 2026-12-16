#!/usr/bin/env bash
# 既存の ~/.ssh/config (実ファイル) を、link がシンボリックリンクで上書きする前に ~/.ssh/config.local へ退避する
set -euo pipefail
if [ -f "$HOME/.ssh/config" ] && [ ! -L "$HOME/.ssh/config" ]; then
  if [ -e "$HOME/.ssh/config.local" ]; then
    echo "❌ ~/.ssh/config (実ファイル) と ~/.ssh/config.local が両方存在します"
    echo "   上書き事故を防ぐため中断しました。~/.ssh/config の内容を config.local に手動で統合してください"
    exit 1
  fi
  cp "$HOME/.ssh/config" "$HOME/.ssh/config.local"
  chmod 600 "$HOME/.ssh/config.local"
  echo "📦 既存の ~/.ssh/config を ~/.ssh/config.local に退避しました"
fi
# ControlPath (接続多重化ソケット) 用ディレクトリ
mkdir -p "$HOME/.ssh/sockets"
chmod 700 "$HOME/.ssh/sockets"
