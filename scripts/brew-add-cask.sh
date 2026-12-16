#!/usr/bin/env bash
# cask をインストールして Brewfile に追記する (macOS 専用)
# 使い方: brew-add-cask.sh <パッケージ名>
set -euo pipefail
if [ $# -ne 1 ]; then
  echo "usage: $0 <パッケージ名>" >&2
  exit 2
fi
# mise を介さず直接実行されたときは、このファイルの位置からリポジトリのルートを求める
MISE_PROJECT_ROOT="${MISE_PROJECT_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
brewfile="$MISE_PROJECT_ROOT/homebrew/Brewfile"
pkg="$1"
if [ "$(uname -s)" != Darwin ]; then
  echo "❌ cask は macOS 専用です"
  exit 1
fi
if grep -q "^cask \"$pkg\"" "$brewfile"; then
  echo "⚠️  $pkg は既にBrewfileに存在します"
else
  brew install --cask "$pkg"
  echo "cask \"$pkg\"" >> "$brewfile"
  echo "✅ $pkg を追加・インストールしました"
fi
