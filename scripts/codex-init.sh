#!/usr/bin/env bash
# Codex の dotfiles プロファイル設定を雛形から生成する
set -euo pipefail
# mise を介さず直接実行されたときは、このファイルの位置からリポジトリのルートを求める
MISE_PROJECT_ROOT="${MISE_PROJECT_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
cfg="$MISE_PROJECT_ROOT/agents/codex/dotfiles.config.toml"
if [ -f "$cfg" ]; then
  echo "⚠️  $cfg は既に存在します"
else
  cp "$cfg.example" "$cfg"
  echo "✅ $cfg を雛形から作成しました"
fi
