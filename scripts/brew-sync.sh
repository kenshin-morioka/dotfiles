#!/usr/bin/env bash
# Brewfile にないインストール済みパッケージを、確認のうえ Brewfile に追記する
# shellcheck disable=SC2001  # 複数行の各行を加工するため sed を使う (${変数//検索/置換} では読みにくくなる)
set -euo pipefail
# mise を介さず直接実行されたときは、このファイルの位置からリポジトリのルートを求める
MISE_PROJECT_ROOT="${MISE_PROJECT_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
brewfile="$MISE_PROJECT_ROOT/homebrew/Brewfile"
# brew bundle dump はコメント・グループ分けを消し、非公式 tap も書き込むため使わず追記だけ行う
# 非公式 tap のパッケージは新規マシンで trust 必須で失敗するため対象外にする
new_formulae=$(comm -23 <(brew list --formula --full-name --installed-on-request | grep -v / | sort) <(brew bundle list --formula --file="$brewfile" | sort))
new_casks=$(comm -23 \
  <(brew info --installed --json=v2 | jq -r '(.casks // [])[] | select(.tap == "homebrew/cask") | .token' | sort) \
  <([ "$(uname -s)" = Darwin ] && brew bundle list --cask --file="$brewfile" | sort))
if [ -z "$new_formulae$new_casks" ]; then
  echo "✅ Brewfile とインストール済みパッケージに差分はありません"
  exit 0
fi
# 言語ランタイム等、Homebrew の責務外のものが紛れ込まないよう確認を挟む (docs/TOOLCHAIN.md)
echo "🔄 Brewfile にないパッケージがインストールされています:"
[ -z "$new_formulae" ] || echo "$new_formulae" | sed 's/^/   brew /'
[ -z "$new_casks" ] || echo "$new_casks" | sed 's/^/   cask /'
answer=""
# 非対話実行では入力を待てないため追記しない
[ -t 0 ] && { read -r -p "Brewfile に追記しますか? [y/N] " answer || true; }
if [[ ! "$answer" =~ ^[yY]$ ]]; then
  echo "⏭️  追記をスキップしました"
  exit 0
fi
[ -z "$new_formulae" ] || echo "$new_formulae" | sed 's/.*/brew "&"/' >> "$brewfile"
[ -z "$new_casks" ] || echo "$new_casks" | sed 's/.*/cask "&"/' >> "$brewfile"
echo "✅ Brewfile に追記しました。必要ならグループ分けを整えてコミットしてください"
