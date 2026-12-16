#!/usr/bin/env bash
# Brewfile の全パッケージをインストールし、古い依存パッケージを更新する
set -euo pipefail
# mise を介さず直接実行されたときは、このファイルの位置からリポジトリのルートを求める
MISE_PROJECT_ROOT="${MISE_PROJECT_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
echo "🍺 パッケージをインストール中..."
brewfile="$MISE_PROJECT_ROOT/homebrew/Brewfile"
brew bundle --file="$brewfile"
# brew bundle は Brewfile 記載のパッケージしか更新しない。依存ライブラリ (llhttp 等) だけが先に上がり
# 依存する側 (libgit2 等) が古いまま残ると dyld: Library not loaded で sheldon 等が動かなくなるため、依存も更新する
formulae=$(brew bundle list --formula --file="$brewfile")
# その OS 向けの formula が 0 件だと brew deps が引数なしで失敗するため飛ばす
[ -n "$formulae" ] || exit 0
# shellcheck disable=SC2086  # 改行区切りのパッケージ名を引数に展開する
deps=$(brew deps --formula --full-name --union $formulae | sort)
# --quiet はエイリアスで入れた formula をエイリアス名 (openssl 等) で出し、brew deps の正規名と一致しないため JSON の正規名を使う
outdated=$(brew outdated --formula --json=v2 | jq -r '.formulae[].name' | sort)
# pin 済みの formula を名指しで brew upgrade すると exit 1 になり setup が止まるため除く
pinned=$(brew list --formula --pinned | sort)
targets=$(comm -12 <(echo "$deps") <(echo "$outdated") | comm -23 - <(echo "$pinned"))
if [ -n "$targets" ]; then
  echo "⬆️  古い依存パッケージを更新中..."
  # brew bundle と同じく確認プロンプトを出さない (setup が [y/n] で止まらないように)
  # shellcheck disable=SC2086
  HOMEBREW_NO_ASK=1 brew upgrade --formula $targets
fi
