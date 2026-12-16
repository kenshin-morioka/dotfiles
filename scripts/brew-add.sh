#!/usr/bin/env bash
# formula をインストールして Brewfile に追記する
# 使い方: brew-add.sh <パッケージ名>
set -euo pipefail
if [ $# -ne 1 ]; then
  echo "usage: $0 <パッケージ名>" >&2
  exit 2
fi
# mise を介さず直接実行されたときは、このファイルの位置からリポジトリのルートを求める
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
