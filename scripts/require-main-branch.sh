#!/usr/bin/env bash
set -euo pipefail
current_branch=$(git branch --show-current)
if [ "$current_branch" != "main" ]; then
  echo "❌ main ブランチで実行してください (現在: $current_branch)"
  exit 1
fi
