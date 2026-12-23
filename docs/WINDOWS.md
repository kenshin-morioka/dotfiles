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

# GitHub の SSH 鍵 (agents は非公開 submodule のため clone 前に必要)
ssh-keygen -t ed25519
cat ~/.ssh/id_ed25519.pub   # GitHub の Settings → SSH and GPG keys に登録する
ssh -T git@github.com

# clone
git clone git@github.com:kenshin-morioka/dotfiles.git ~/src/github.com/kenshin-morioka/dotfiles
cd ~/src/github.com/kenshin-morioka/dotfiles
brew install mise
mise trust --all

# レジストリ設定 (setup が npm / PyPI のパッケージを入れる前に反映する。op の導入は下記)
op account add --address my.1password.com
eval "$(op signin --account my.1password.com)"
mise run pkg-registry-sync   # 成功してから次へ進む

mise run setup
exec zsh   # 初回はプラグイン取得が終わるまで待つ (Ctrl+C しない)
```

`op` は [1Password CLI の公式手順](https://www.1password.dev/cli/get-started/#step-1-install-1password-cli)の Linux → APT で入れる。WSL からは 1Password アプリとの連携が使えないため、上のとおり手動でサインインする (WSL の実機では未検証)。

リポジトリは必ず WSL 側 (`~/src`) に置く。`/mnt/c` 配下に置くと `git` や `node_modules` の操作が遅くなる。

### 3. Windows 側 (PowerShell・管理者不要)

```powershell
powershell -ExecutionPolicy Bypass -File \\wsl.localhost\Ubuntu\home\<ユーザー名>\src\github.com\kenshin-morioka\dotfiles\windows\setup.ps1
```

`windows/winget.json` のアプリを入れ、WezTerm が WSL 内の `wezterm/wezterm.lua` を読むよう環境変数 `WEZTERM_CONFIG_FILE` を設定する。実行後に WezTerm を完全に終了して起動し直し、WSL のホーム (`/home/<ユーザー名>`) で開くことを確認する。

WSL 内で `command -v win32yank.exe` が見つからないときは、PowerShell で `wsl --shutdown` してから WSL を開き直す (Windows 側の PATH は WSL の起動時に取り込まれる)。`wsl --shutdown` は実行中の**すべての WSL ディストリビューション**を終了するため、実行前に作業を保存し、他の処理を止めておく。

## つまずきやすい点

| 症状 | 原因と対処 |
| ---- | ---- |
| `sudo` のパスワードが通らない | Windows のパスワードではなく、Ubuntu の初回起動で作ったもの。入力中は何も表示されない。忘れたら `wsl -d Ubuntu -u root` で入り `passwd <ユーザー名>` |
| `wsl` で入った環境が違う | Ubuntu が複数あると既定 (`wsl -l -v` の `*`) に入る。`wsl --set-default Ubuntu` |
| `wsl` が終了コード 1618 で失敗、setup 中に WSL が落ちた | 別のインストールが実行中。Windows Update や Microsoft Store の更新が動いていないか確認し、終わってから Ubuntu を開き直し、`cd ~/src/github.com/kenshin-morioka/dotfiles` して `mise run setup` を再実行 (`setup` はこのリポジトリの `mise.toml` にだけあり、冪等) |
| 初回ログインで `zsh-newuser-install` が出る | `q` で抜ける (`0` や `2` は `~/.zshrc` が実ファイルになりリンクと衝突する)。`mise run setup` で `.zshrc` がリンクされる |
| `mise: command not found` | `.zshrc` のリンク前は zsh が Linuxbrew の PATH を知らない。`eval "$(/home/linuxbrew/.linuxbrew/bin/brew shellenv)"` を実行する |
| `sheldon` が `Auth (-16)` で失敗し `abbr` が無い | `git/.gitconfig` が https を SSH に書き換え、sheldon は ssh-agent で認証する。`eval "$(ssh-agent -s)"` → `ssh-add ~/.ssh/id_ed25519` → `sheldon lock --update` (初回だけ) |
| `ghq get` で `~/ghq` に clone された | リンク前は `ghq.root` が未設定。`agents` は `mise run setup` が submodule として取得するので `ghq get` しない |
| `vim` で素の vim が開く | `.zshrc` を読む前のシェル。`exec zsh` で入り直す |
| `mise run nvim-update` が git の ID 未設定で失敗 | `nvim-update` は commit・push・PR 作成まで行うため WSL では使わない。WSL で commit するなら `~/.gitconfig.local` に `[user]` の `name` / `email` を書く |
| nvim の `smart-splits` の backends 警告 | tmux の外では出るだけで無害 |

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
- **パッケージマネージャのレジストリ設定**: `op` が無い、または未サインインだと、`mise run setup` は警告だけ出して続行し、レジストリ設定とクールダウンなしでパッケージを入れる。手順どおり `setup` の前に `mise run pkg-registry-sync` を成功させておく
- **`wezterm cli` を使う機能**: `tma`、`claude-worktree-resume-all`、Neovim の `<leader>mp` は WSL 内から Windows の WezTerm を操作できないため動かない可能性が高い
- **WezTerm の `Ctrl+hjkl`**: WSL ドメインでは前面プロセス名で tmux を判定できず、tmux 内でもペイン移動が WezTerm 側になる可能性がある (推測。未検証)
