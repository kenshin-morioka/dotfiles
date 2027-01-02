#!/usr/bin/env bash
set -euo pipefail
MISE_PROJECT_ROOT="${MISE_PROJECT_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
echo "🍺 パッケージをインストール中..."
brewfile="$MISE_PROJECT_ROOT/homebrew/Brewfile"
# WezTerm の中で setup を実行しても、WezTerm の更新でアプリが終了して setup が止まらないようにする
# (起動中の WezTerm には再起動時に反映される)
HOMEBREW_NO_UPGRADE_QUIT_CASKS=1 brew bundle --file="$brewfile"
# brew bundle は Brewfile 記載のパッケージしか更新しない。依存ライブラリ (llhttp 等) だけが先に上がり
# 依存する側 (libgit2 等) が古いまま残ると dyld: Library not loaded で sheldon 等が動かなくなるため、依存も更新する
formulae=$(brew bundle list --formula --file="$brewfile")
# その OS 向けの formula が 0 件だと brew deps が引数なしで失敗するため飛ばす
if [ -n "$formulae" ]; then
  # shellcheck disable=SC2086  # 改行区切りのパッケージ名を引数に展開する
  deps=$(brew deps --formula --full-name --union $formulae | sort)
  # --quiet はエイリアスで入れた formula をエイリアス名 (openssl 等) で出し、brew deps の正規名と一致しないため JSON の正規名を使う
  outdated=$(brew outdated --formula --json=v2 | jq -r '.formulae[].name' | sort)
  # pin 済みの formula を名指しで brew upgrade すると exit 1 になり setup が止まるため除く
  pinned=$(brew list --formula --pinned | sort)
  upgradable_deps=$(comm -12 <(echo "$deps") <(echo "$outdated") | comm -23 - <(echo "$pinned"))
  if [ -n "$upgradable_deps" ]; then
    echo "⬆️  古い依存パッケージを更新中..."
    # brew bundle と同じく確認プロンプトを出さない (setup が [y/n] で止まらないように)
    # shellcheck disable=SC2086
    HOMEBREW_NO_ASK=1 brew upgrade --formula $upgradable_deps
  fi
fi
# version :latest の cask は brew bundle の既定では更新されない。pi のヘッダーのミドナは
# WezTerm 20250208 以降の nightly が自前で描くオクタント (U+1CD00〜) に依存するため、最新へ更新する
if [ "$(uname -s)" = Darwin ]; then
  HOMEBREW_NO_UPGRADE_QUIT_CASKS=1 HOMEBREW_NO_ASK=1 brew upgrade -q --cask --greedy-latest wezterm@nightly
  wezterm_version=$(wezterm --version 2>/dev/null | awk '{print $2}' || true)
  wezterm_date="${wezterm_version%%-*}"
  if [[ ! "$wezterm_date" =~ ^[0-9]{8}$ ]] || ((wezterm_date < 20250208)); then
    echo "❌ WezTerm を 20250208 以降の nightly に更新できませんでした (${wezterm_version:-unknown})" >&2
    exit 1
  fi
fi
