#!/usr/bin/env bash
set -euo pipefail
MISE_PROJECT_ROOT="${MISE_PROJECT_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
cfg="$MISE_PROJECT_ROOT/agents/codex/dotfiles.config.toml"
if [ -f "$cfg" ]; then
  echo "⚠️  $cfg は既に存在します"
else
  cp "$cfg.example" "$cfg"
  echo "✅ $cfg を雛形から作成しました"
fi
