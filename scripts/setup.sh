#!/usr/bin/env bash
# 新マシンのセットアップを一括実行する (冪等・再実行可)
set -euo pipefail
# mise を介さず直接実行されたときは、このファイルの位置からリポジトリのルートを求める
MISE_PROJECT_ROOT="${MISE_PROJECT_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
platform=$("$MISE_PROJECT_ROOT/scripts/platform.sh")
echo "🚀 セットアップを開始します... ($platform)"
# Homebrew (Linux では Linuxbrew) は前提条件。未インストールなら明確に案内して中断する（自動インストールはしない）
if ! command -v brew >/dev/null 2>&1; then
  echo "❌ Homebrew がインストールされていません"
  if [ "$platform" != macos ]; then
    echo "   Linuxbrew の前提パッケージを先に入れてください (docs/WINDOWS.md 参照):"
    echo "   sudo apt install -y build-essential procps curl file git zsh locales"
  fi
  echo "   以下を実行してから再度 mise run setup を実行してください (Linux ではインストーラが表示する shellenv の設定も必要です):"
  # shellcheck disable=SC2016  # 利用者が実行するコマンドをそのまま表示するため、展開しない
  echo '   /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"'
  exit 1
fi
mise run brew
echo "📥 submodule を取得中..."
git -C "$MISE_PROJECT_ROOT" submodule update --init
# pull 時に submodule も更新し、post-merge フックの link で新規スキル等を反映させる (.git/config に書くためリポジトリ追跡外)
git -C "$MISE_PROJECT_ROOT" config submodule.recurse true
# 雛形から生成する git 追跡外ファイルは、link より先に作っておく (無いと link で skip される)
mise run codex-init
mise run link
if [ "$platform" = macos ]; then
  mise run macos-defaults
  mise run macos-app
else
  mise run linux-check
fi
# fzf キーバインド: install スクリプトは ~/.fzf.zsh を同内容で再生成するだけなので再実行しても安全（冪等）。
# --no-update-rc により rc ファイルへの追記を抑止する（.zshrc はリポジトリへのシンボリックリンクのため、書き換えられると差分が発生する）。
echo "🔑 fzf キーバインドをセットアップ中..."
"$(brew --prefix)/opt/fzf/install" --key-bindings --completion --no-update-rc --no-bash --no-fish
mise run tmux-init
echo "🪝 pre-commit フックを設定中..."
# 共通ゲートの core.hooksPath (git/gate.gitconfig) があると pre-commit install は拒否するため、この実行に限り空にする。
# フックは .git/hooks に入り、共通ゲートのディスパッチャから連鎖して呼ばれる
cd "$MISE_PROJECT_ROOT" && GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=core.hooksPath GIT_CONFIG_VALUE_0='' pre-commit install
echo "🤝 mise 設定を信頼中..."
mise trust "$MISE_PROJECT_ROOT/mise/config.toml" || true
# 後続の mise install (pypi / npm) がガード付きレジストリとクールダウンを通るよう先に反映する。
# 1Password 未サインイン・op 未導入でも後続のセットアップは続ける
mise run pkg-registry-sync || echo "⚠️  パッケージマネージャのレジストリ設定を同期できませんでした。1Password にサインイン後に mise run pkg-registry-sync を実行してください"
# tflint は Homebrew ではなく mise (mise/config.toml) で管理している。task.run_auto_install = false のため明示的にインストールする
echo "🔧 tflint をインストール中..."
mise install tflint
# aws-mcp が shim (~/.local/share/mise/shims/mcp-proxy-for-aws) を参照するため、同様に明示的にインストールする
echo "🔧 mcp-proxy-for-aws をインストール中..."
mise install "pypi:mcp-proxy-for-aws"
# nvim の ruby_lsp (Mason が gem で入れる) に Ruby が必要なため、新しいマシンでも入れておく
echo "🔧 ruby をインストール中..."
mise install ruby
# macOS では Homebrew cask で入る claude-code / codex を、Linux では mise (mise/config.toml の os = ["linux"]) で入れる
if [ "$platform" != macos ]; then
  echo "🔧 claude-code / codex をインストール中..."
  mise install node "npm:@anthropic-ai/claude-code" "npm:@openai/codex"
fi
# 一部の登録に失敗しても後続のセットアップは続ける
mise run mcp-sync || echo "⚠️  MCP サーバーの同期に失敗した項目があります。上の表示を確認して mise run mcp-sync を再実行してください"
# 警告や確認が他の出力に埋もれないよう最後に実行する
mise run brew-sync
mise run brew-check
# link の後のステップやツールがリンクを実ファイルに置き換えていても気づけるよう、全ステップの後に点検する
if ! mise run doctor; then
  echo "❌ リンク状態に問題があります。上の表示を確認して直し、mise run setup を再実行してください"
  exit 1
fi
echo "✅ セットアップが完了しました！"
