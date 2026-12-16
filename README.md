# dotfiles

macOS向けの個人用dotfiles設定ファイル集です。

<details>
<summary>English</summary>

Personal dotfiles configuration for macOS.

## Setup

1. Clone: `ghq get git@github.com:kenshin-morioka/dotfiles.git` (the `agents` submodule is fetched by `mise run setup`; it requires access to the private `agents` repo)
2. Install Homebrew: `/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"`
3. Install mise and trust this repo: `brew install mise && mise trust --all`
4. Run `mise run setup` (idempotent — safe to re-run)
5. Post-install manual steps:
   - Launch tmux and press `Ctrl-b I` to fetch plugins
   - Launch Codex and run `/hooks` to trust the hooks registered in `~/.codex/hooks.json` (they do not run until trusted; repeat whenever a hook is added or changed)
   - Assign `~/Applications/OpenInNeovim.app` as the default opener via Finder → `Cmd+I` → "Open with" → "Change All...". If TCC prompts get annoying across folders (Desktop / Documents / etc.), add `OpenInNeovim.app` to System Settings → Privacy & Security → Full Disk Access.

Run `mise tasks` to list the individual tasks.

### Windows (WSL2) / Linux

Windows is supported through WSL2 (Ubuntu + Linuxbrew); see [docs/WINDOWS.md](docs/WINDOWS.md) (Japanese).

## Machine-local Settings

Machine-specific settings live outside git: `~/.zshrc.local`, `~/.gitconfig.local` (git identity), `~/.gitconfig.work` (if used, load it from `~/.gitconfig.local` with `includeIf`), and `~/.ssh/config.local`.

## Pinned Plugins

See the Japanese section "プラグインの版固定と更新".

## Troubleshooting

See the Japanese section "トラブルシューティング".

</details>

## セットアップ

### 1. リポジトリのクローン

```bash
ghq get git@github.com:kenshin-morioka/dotfiles.git
# または
git clone git@github.com:kenshin-morioka/dotfiles.git ~/src/github.com/kenshin-morioka/dotfiles
```

`agents` submodule（非公開リポジトリ）は `mise run setup` が取得します。取得にはそのリポジトリへのアクセス権が必要です。

### 2. Homebrewのインストール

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
- Codex を起動し `/hooks` で `~/.codex/hooks.json` の hook を trust する (trust するまで hook は動かない。hook を追加・変更したときも同じ)
- Finder で対象ファイルを選択 → `Cmd+I` → 「このアプリケーションで開く」を `OpenInNeovim` に変更 → 「すべてを変更...」で拡張子ごとに固定。複数フォルダ (デスクトップ / 書類 等) で毎回 TCC プロンプトが出るのが煩わしい場合は、システム設定 → プライバシーとセキュリティ → フルディスクアクセスに `OpenInNeovim.app` を追加

### Windows (WSL2) / Linux

Windows は WSL2 (Ubuntu + Linuxbrew) で動かします。手順は [docs/WINDOWS.md](docs/WINDOWS.md) を参照。

## マシンローカル設定

マシン固有の設定は git 追跡外の `~/.zshrc.local`・`~/.gitconfig.local`（Git のユーザー情報）・`~/.gitconfig.work`（使う場合は `~/.gitconfig.local` から `includeIf` で読み込む）・`~/.ssh/config.local` に置きます。

## プラグインの版固定と更新

zsh (sheldon)・tmux (TPM) プラグインと lazy.nvim 本体は、タグ・コミットで固定しています。更新するときは、最新リリースタグのうち公開から 2 日以上たったものを選びます（公開日は各リポジトリのリリースページで確認）。

- zsh プラグイン: `sheldon/plugins.toml` の `rev` とコメントを書き換える。SHA は `git ls-remote <URL> '<タグ>' '<タグ>^{}'` の `^{}` の行（なければタグ本体）を使う
- tmux プラグイン: `tmux/tmux.conf` の `@plugin` のタグを書き換え、`~/.config/tmux/plugins/<repo>` を削除して tmux で prefix + I
- TPM 本体: `tmux-init` タスクの `tpm_rev` と `tmux/tmux.conf` のタグを同じ版に揃える。導入済みの `~/.config/tmux/plugins/tpm` は `fetch` して `checkout <SHA>` で切り替える
- lazy.nvim 本体: `mise run nvim-update`

## トラブルシューティング

- mise の trust エラー（`Config files ... are not trusted`）: 表示された設定ファイルを `mise trust <パス>` で信頼する
- pre-commit フックが未設定: `mise run setup` を再実行する
