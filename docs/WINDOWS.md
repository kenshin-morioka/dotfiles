# Windows (WSL2) セットアップ

Windows では WSL2 の Ubuntu を Linux 環境として使う。zsh・tmux・Neovim などの CLI は WSL 内に入れ、Windows 側には GUI アプリ (WezTerm) とクリップボード連携用の `win32yank` だけを入れる。

## 手順

### 1. WSL2 の導入 (Windows 側・管理者 PowerShell)

```powershell
wsl --install -d Ubuntu
```

インストールが 0% から進まないときは、Microsoft Store を経由しない `--web-download` を付ける。

```powershell
wsl --install -d Ubuntu --web-download
```

再起動後、Ubuntu を起動して初回ユーザーを作る。

### 2. WSL (Ubuntu) 内

```bash
# 前提パッケージ (Linuxbrew の要件・zsh・ロケール)
sudo apt update && sudo apt install -y build-essential procps curl file git zsh locales
sudo locale-gen en_US.UTF-8
chsh -s "$(command -v zsh)"

# Linuxbrew (インストーラが表示する "Next steps" の shellenv 設定も実行する)
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
eval "$(/home/linuxbrew/.linuxbrew/bin/brew shellenv)"

# clone (agents は非公開 submodule のため、先に GitHub への SSH 認証を済ませておく)
git clone git@github.com:kenshin-morioka/dotfiles.git ~/src/github.com/kenshin-morioka/dotfiles
cd ~/src/github.com/kenshin-morioka/dotfiles
brew install mise
mise trust --all
mise run setup
```

リポジトリは必ず WSL 側 (`~/src`) に置く。`/mnt/c` 配下に置くと `git` や `node_modules` の操作が遅くなる。

### 3. Windows 側 (PowerShell・管理者不要)

```powershell
powershell -ExecutionPolicy Bypass -File \\wsl.localhost\Ubuntu\home\<ユーザー名>\src\github.com\kenshin-morioka\dotfiles\windows\setup.ps1
```

`windows/winget.json` のアプリを入れ、WezTerm が WSL 内の `wezterm/wezterm.lua` を読むよう環境変数 `WEZTERM_CONFIG_FILE` を設定する。実行後に WezTerm を起動し直す。

## OS ごとの出し分け

| 対象 | 方法 |
| ---- | ---- |
| Homebrew パッケージ | `homebrew/Brewfile` の `if OS.mac?` で macOS 専用 (cask・`terminal-notifier` 等) を除外 |
| `claude-code` / `codex` | macOS は cask、Linux は `mise/config.toml` の `os = ["linux"]` |
| シンボリックリンク | `symlinks.txt` の `[macos]` `[linux]` `[wsl]` 見出し以降をその OS でのみ作成 |
| セットアップ手順 | `mise run setup` が `scripts/platform.sh` (macos / wsl / linux) で分岐。`macos-defaults` `macos-app` は macOS のみ |
| zsh・ssh・tmux | `.zshrc` は Homebrew の場所を判定、`ssh/config` は `IgnoreUnknown UseKeychain`、`tmux.conf` は `pbcopy` / `win32yank.exe` を判定、`.zshrc` は WSL のときだけ OSC 7 で WezTerm にカレントディレクトリを通知 |
| WezTerm | `wezterm.lua` が Windows のときだけ WSL を既定ドメインにする |
| Windows 側のアプリ | `windows/` に隔離 (macOS では参照されない) |

## 入れないもの・既知の制限

- **Linux で入れないもの**: `bash`・`coreutils` (標準で足りる)、`ollama` (Windows 側に入れる想定)、`ffmpeg`・`imagemagick`・`poppler`・`exiftool`・`fdupes`、`terminal-notifier`、`1password-cli`、`session-manager-plugin` (必要なら手動で入れる)
- **`wezterm cli` を使う機能**: `tma`、`claude-worktree-resume-all`、Neovim の `<leader>mp` は WSL 内から Windows の WezTerm を操作できないため動かない可能性が高い
- **WezTerm の `Ctrl+hjkl`**: WSL ドメインでは前面プロセス名で tmux を判定できず、tmux 内でもペイン移動が WezTerm 側になる可能性がある (推測。未検証)
