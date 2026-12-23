#!/usr/bin/env bash
set -euo pipefail
if [ $# -ne 1 ]; then
  echo "usage: $0 <パッケージ名>" >&2
  exit 2
fi
MISE_PROJECT_ROOT="${MISE_PROJECT_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
brewfile="$MISE_PROJECT_ROOT/homebrew/Brewfile"
pkg="$1"
if grep -q "^brew \"$pkg\"" "$brewfile"; then
  echo "⚠️  $pkg は既にBrewfileに存在します"
else
  brew install "$pkg"
  echo "brew \"$pkg\"" >> "$brewfile"
  echo "✅ $pkg を追加・インストールしました"
fi
