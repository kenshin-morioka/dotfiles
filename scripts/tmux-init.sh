#!/usr/bin/env bash
# TPM (Tmux Plugin Manager) をインストールする
set -euo pipefail
tpm_dir="$HOME/.config/tmux/plugins/tpm"
if [ -d "$tpm_dir" ]; then
  echo "⚠️  TPM は既にインストール済みです: $tpm_dir"
else
  echo "📦 TPM をクローン中..."
  # タグ付け替えの影響を受けないよう、コミット SHA で固定する (tmux/tmux.conf の @plugin の tpm と同じ v3.1.0)
  tpm_rev="7bdb7ca33c9cc6440a600202b50142f401b6fe21"
  git clone https://github.com/tmux-plugins/tpm "$tpm_dir"
  # 固定版に切り替えられなかったら、未固定のまま「導入済み」と扱われないよう取得物を消して止める
  git -C "$tpm_dir" -c advice.detachedHead=false checkout "$tpm_rev" || { rm -rf "$tpm_dir"; exit 1; }
  echo "✅ TPM をインストールしました。tmux 起動後に prefix + I でプラグインを取得してください"
fi
