#!/usr/bin/env bash
set -euo pipefail
if [ $# -ne 1 ]; then
  echo "usage: $0 <パッケージ名>" >&2
  exit 2
fi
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
