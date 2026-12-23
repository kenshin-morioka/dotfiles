# dotfiles

macOS（および WSL2 / Linux）向けの個人用 dotfiles 設定ファイル集です。

## セットアップ

### 1. リポジトリのクローン

```bash
git clone git@github.com:kenshin-morioka/dotfiles.git ~/src/github.com/kenshin-morioka/dotfiles
```

`agents` submodule（非公開リポジトリ）は `mise run setup` が取得します。取得にはそのリポジトリへのアクセス権が必要です。

### 2. Homebrew のインストール

```bash
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
```

### 3. 一括セットアップ

```bash
cd ~/src/github.com/kenshin-morioka/dotfiles
brew install mise
mise trust --all
mise run setup
```

冪等なので、途中で失敗しても再実行するだけで揃います。個別のタスクは `mise tasks` で一覧できます。

### 4. セットアップ後の手動作業

- tmux を起動し `Ctrl-b I` (Shift+i) でプラグインを取得
- Codex にキーチェーン保存でログイン (`command codex -c 'cli_auth_credentials_store="keyring"' login`) し、`/hooks` で `~/.codex/hooks.json` の hook を trust する (trust するまで hook は動かない。hook を追加・変更したときも同じ)
- Antigravity CLI を使う場合は `agents/antigravity/sync_permissions.sh` を実行して `permissions.deny` を反映する
- OAuth が必要な MCP サーバーは、Claude Code / Antigravity CLI では `/mcp`、Codex では対話端末で `mise run mcp-sync`（または `codex mcp login <名前>`）からログインする
- Finder で対象ファイルを選択 → `Cmd+I` → 「このアプリケーションで開く」を `OpenInNeovim` に変更 → 「すべてを変更...」で拡張子ごとに固定。複数フォルダ (デスクトップ / 書類 等) で毎回 TCC プロンプトが出るのが煩わしい場合は、システム設定 → プライバシーとセキュリティ → フルディスクアクセスに `OpenInNeovim.app` を追加

### Windows (WSL2) / Linux

Windows は WSL2 (Ubuntu + Linuxbrew) で動かします。手順は [docs/WINDOWS.md](docs/WINDOWS.md) を参照。

## マシンローカル設定

マシン固有の設定は git 追跡外のファイルに置きます。リンク対象のファイルをリポジトリ配下に新規作成した場合は、作成後に `mise run link` を実行します。ホーム側に実ファイルが既にある場合は、先に内容をリポジトリ配下のファイルへ移します（そのまま実行すると、実ファイルは `~/.local/state/dotfiles/backup/` に退避され、読み込まれなくなります）。

- `zsh/.zshrc.local`（`~/.zshrc.local` にリンク）
- `git/.gitconfig.local`（`~/.gitconfig.local` にリンク。Git のユーザー情報）
- `git/.gitconfig.work`（リンクされない。使う場合は `git/.gitconfig.local` の `includeIf` でリポジトリ内のパス（`~/src/github.com/kenshin-morioka/dotfiles/git/.gitconfig.work` 等）を指定して読み込む）
- `~/.ssh/config.local`（`ssh/config` の先頭から `Include` で読み込む）

## プラグインの版固定と更新

zsh (sheldon)・tmux (TPM)・Neovim (lazy.nvim) のプラグインと、TPM・lazy.nvim 本体はタグ・コミットで固定し、公開から 2 日以上たった版へ更新します。手動更新するものは各リポジトリのリリースページで公開日を確認し、最新リリースタグを選びます。

- zsh プラグイン: `sheldon/plugins.toml` の `rev` とコメントを書き換える。SHA は `git ls-remote <URL> '<タグ>' '<タグ>^{}'` の `^{}` の行（なければタグ本体）を使う
- tmux プラグイン: `tmux/tmux.conf` の `@plugin` のタグを書き換え、`~/.config/tmux/plugins/<repo>` を削除して tmux で prefix + I
- TPM 本体: `scripts/tmux-init.sh` の `tpm_rev` と `tmux/tmux.conf` のタグを同じ版に揃える。導入済みの `~/.config/tmux/plugins/tpm` は `fetch` して `checkout <SHA>` で切り替える
- Neovim プラグイン・lazy.nvim 本体: `mise run nvim-update`（`nvim/lua/extensions/lazy-min-age.lua` によりコミット・タグ日時から 2 日以上たった版へ自動限定して更新し、`nvim/lazy-lock.json` の PR を作成。WSL では使わない。詳細は [docs/WINDOWS.md](docs/WINDOWS.md) を参照）

## トラブルシューティング

- mise の trust エラー（`Config files ... are not trusted`）: 表示された設定ファイルを `mise trust <パス>` で信頼する
- pre-commit フックが未設定: `mise run setup` を再実行する
