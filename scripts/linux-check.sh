#!/usr/bin/env bash
# Linux / WSL の前提 (zsh・ロケール・Windows 側クリップボード連携) を確認して警告する
set -euo pipefail
# mise を介さず直接実行されたときは、このファイルの位置からリポジトリのルートを求める
MISE_PROJECT_ROOT="${MISE_PROJECT_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
warn() { echo "⚠️  $1"; }
command -v zsh >/dev/null 2>&1 || warn "zsh がありません: sudo apt install -y zsh"
case "${SHELL:-}" in
  */zsh) ;;
  *) warn "ログインシェルが zsh ではありません: chsh -s \"$(command -v zsh || echo /usr/bin/zsh)\"" ;;
esac
# zsh/.zshenv が LC_ALL=en_US.UTF-8 を指定するため、未生成だと警告が出る
locale -a 2>/dev/null | grep -Ei '^en_US\.utf-?8$' >/dev/null || warn "en_US.UTF-8 ロケールがありません: sudo locale-gen en_US.UTF-8"
if [ "$("$MISE_PROJECT_ROOT/scripts/platform.sh")" = wsl ]; then
  # tmux のコピーと Neovim のクリップボードが Windows 側のクリップボードを使うために必要
  command -v win32yank.exe >/dev/null 2>&1 || warn "win32yank.exe がありません。Windows 側で windows/setup.ps1 を実行してください"
fi
echo "✅ Linux の前提を確認しました"
