# dotfiles

macOS向けの個人用dotfiles設定ファイル集です。

<details>
<summary>English</summary>

Personal dotfiles configuration for macOS.

## Contents

| Directory                 | Description                                                                    |
| ------------------------- | ------------------------------------------------------------------------------ |
| `nvim/`                   | Neovim config (lazy.nvim, LSP, Telescope, NeoTree, etc.)                       |
| `wezterm/`                | WezTerm terminal config                                                        |
| `tmux/`                   | tmux config (TPM, resurrect, continuum, vim-tmux-navigator)                    |
| `zsh/`                    | Zsh config (.zshrc, .zshenv)                                                   |
| `sheldon/`                | sheldon (zsh plugin manager) config                                            |
| `homebrew/`               | Brewfile (package management)                                                  |
| `mise/`                   | mise version manager config                                                    |
| `atuin/`                  | atuin shell history config                                                     |
| `starship.toml`           | Starship prompt config                                                         |
| `CLAUDE.md` / `AGENTS.md` | Repository instructions for Claude Code and Codex                              |
| `agents/`                 | AI agent config (private submodule): skills, checklists, Claude Code / Codex   |
| `git/`                    | Git config (`.gitconfig`; identity lives in untracked `.gitconfig.local`)      |
| `act/`                    | GitHub Actions local runner config                                             |
| `github-copilot/`         | GitHub Copilot for IntelliJ version metadata                                   |
| `flipper/`                | Flipper (mobile app debugger) settings                                         |
| `cowsay/`                 | Custom cowsay cow files                                                        |
| `macos/`                  | AppleScript source for macOS launcher .app                                     |
| `windows/`                | Windows host side for WSL2 (winget packages, `setup.ps1`)                      |
| `scripts/`                | Helper scripts (platform detection, OS-filtered symlink list, relink)          |
| `ssh/`                    | SSH client config (generic settings only; hosts live in `~/.ssh/config.local`) |
| `docs/`                   | Keybinding cheatsheet, toolchain policy, skills workflow                       |

## Setup

Basically a single `mise run setup` does everything (idempotent — safe to re-run).

1. Clone: `ghq get git@github.com:kenshin-morioka/dotfiles.git` (the `agents` submodule is fetched by `mise run setup`; it requires access to the private `agents` repo)
2. Install Homebrew: `/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"`
3. Install mise and trust this repo: `brew install mise && mise trust --all`
4. Run `mise run setup` — this runs `mise run brew` (packages), `mise run link` (symlinks), `mise run macos-defaults`, `mise run macos-app` (Finder-double-click → Neovim launcher .app), fzf keybindings install, `mise run codex-init` (Codex profile from template), `mise run tmux-init` (TPM), `pre-commit install`, `mise trust`, `mise run mcp-sync` (MCP servers), `mise run brew-sync`, `mise run brew-check`, and `mise run doctor` (link check; setup fails on mismatch) all at once
5. Post-install manual steps:
   - Launch tmux and press `Ctrl-b I` to fetch plugins
   - Launch Codex and run `/hooks` to trust the hooks registered in `~/.codex/hooks.json` (they do not run until trusted; repeat whenever a hook is added or changed)
   - Assign `~/Applications/OpenInNeovim.app` as the default opener via Finder → `Cmd+I` → "Open with" → "Change All...". If TCC prompts get annoying across folders (Desktop / Documents / etc.), add `OpenInNeovim.app` to System Settings → Privacy & Security → Full Disk Access.

Each step can also be run individually (see Tasks below).

### Windows (WSL2) / Linux

Windows is supported through WSL2 (Ubuntu + Linuxbrew); see [docs/WINDOWS.md](docs/WINDOWS.md) (Japanese). The same `mise run setup` runs inside WSL, skipping macOS-only steps (`macos-defaults`, `macos-app`) and casks. Windows-only pieces (WezTerm via winget, clipboard bridge) live in `windows/` and never affect macOS.

## Tasks

| Command | Description |
| --- | --- |
| `mise run setup` | One-shot machine setup (idempotent, safe to re-run) |
| `mise run link` | Create symlinks |
| `mise run unlink` | Remove symlinks |
| `mise run doctor` | Check links against `symlinks.txt` (exit 1 on mismatch) and list unmanaged entries in skill directories as info (read-only) |
| `mise run brew` | Install all packages from Brewfile and upgrade their outdated dependencies |
| `mise run brew-add xxx` | Add and install a package |
| `mise run brew-add-cask xxx` | Add and install a cask |
| `mise run brew-sync` | Append installed packages missing from Brewfile (after y/N confirmation; third-party tap packages are excluded) |
| `mise run brew-check` | Detect deprecated packages / third-party taps in Brewfile, leftovers not in Brewfile, and broken library links |
| `mise run nvim-update` | Run `:Lazy sync` headlessly and open a PR for `lazy-lock.json` (run on `main`) |
| `mise run lazy-commit` | Commit `lazy-lock.json` only and open a PR (after updating in nvim; run on `main`) |
| `mise run macos-app` | Build the Finder-double-click → Neovim launcher .app into `~/Applications` |
| `mise run macos-defaults` | Apply macOS defaults (keyboard repeat, Caps Lock ↔ Control swap, Caps Lock input-source switch, Finder, screenshots, .DS_Store, Dock, hot corners, WezTerm press-and-hold) |
| `mise run claude-json-migrate` | Turn `~/.claude.json` from a symlink into this repo back into a real file (one-time, for machines set up before; quit Claude Code first, and Chrome too if you use the Chrome extension) |
| `mise run mcp-sync` | Register MCP servers from `agents/mcp/servers.json` to Claude Code (user scope) and Codex (`--dry-run` to preview) |

## Package Management

See [docs/TOOLCHAIN.md](docs/TOOLCHAIN.md) (Japanese) for which tool (Homebrew / mise / project) owns what.

## Pinned Plugins

zsh (sheldon) and tmux (TPM) plugins are pinned to a tag or commit instead of following a branch head. See the Japanese section "プラグインの版固定と更新" for how to update them.

## Machine-local Settings

Machine-specific settings live outside git: `~/.zshrc.local` (sourced at the end of `.zshrc`), `~/.gitconfig.local` (git identity/credentials), `~/.gitconfig.work` (per-directory work identity via `includeIf`), and `~/.ssh/config.local` (SSH host definitions, auto-included from `ssh/config`). See the Japanese section for details.

</details>

## 含まれる設定

| ディレクトリ              | 説明                                                                       |
| ------------------------- | -------------------------------------------------------------------------- |
| `nvim/`                   | Neovim設定（lazy.nvim、LSP、Telescope、NeoTree等）                         |
| `wezterm/`                | WezTermターミナル設定                                                      |
| `tmux/`                   | tmux設定（TPM、resurrect、continuum、vim-tmux-navigator）                  |
| `zsh/`                    | Zsh設定（.zshrc、.zshenv）                                                 |
| `sheldon/`                | sheldon（zshプラグインマネージャ）設定                                     |
| `homebrew/`               | Brewfile（パッケージ管理）                                                 |
| `mise/`                   | miseバージョン管理設定                                                     |
| `atuin/`                  | atuinシェル履歴設定                                                        |
| `starship.toml`           | Starshipプロンプト設定                                                     |
| `CLAUDE.md` / `AGENTS.md` | Claude Code / Codex 共通のリポジトリルール                                 |
| `agents/`                 | AI エージェント設定（非公開 submodule。スキル・ツール固有設定）            |
| `git/`                    | Git 設定（`.gitconfig`。ユーザー情報は git 追跡外の `.gitconfig.local`）   |
| `act/`                    | GitHub Actions ローカル実行設定                                            |
| `github-copilot/`         | GitHub Copilot for IntelliJ のバージョン情報                               |
| `flipper/`                | Flipper（モバイルアプリデバッガ）設定                                      |
| `cowsay/`                 | cowsay のカスタム cow ファイル                                             |
| `macos/`                  | macOS 用ランチャー .app の AppleScript ソース                              |
| `windows/`                | WSL2 用の Windows ホスト側設定（winget パッケージ・`setup.ps1`）           |
| `scripts/`                | 補助スクリプト（OS 判定・OS 別リンク一覧・relink）                         |
| `ssh/`                    | SSH クライアント設定（汎用設定のみ。ホスト定義は `~/.ssh/config.local`）   |
| `docs/`                   | キーバインドチートシート・ツール管理方針・スキル運用                       |

## セットアップ

基本は `mise run setup` 一発で完了します（冪等なので何度実行しても安全です）。

### 1. リポジトリのクローン

```bash
ghq get git@github.com:kenshin-morioka/dotfiles.git
# または
git clone git@github.com:kenshin-morioka/dotfiles.git ~/src/github.com/kenshin-morioka/dotfiles
```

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

以下がまとめて実行されます。各ステップは冪等なので、途中で失敗しても再実行するだけで続きから揃います。

| ステップ | 内容 |
| -------- | ---- |
| `mise run brew` | Brewfile の全パッケージをインストールし、古い依存パッケージを更新 |
| `git submodule update --init` | `agents`（非公開リポジトリ `agents`）を取得 |
| `git config submodule.recurse true` | pull 時に submodule も更新する（このリポジトリのみ） |
| `mise run link` | シンボリックリンクを作成（スキルは `~/.claude/skills/` と `~/.agents/skills/` にスキル単位でリンク） |
| `mise run macos-defaults` | macOS defaults を適用 |
| `mise run macos-app` | Finder ダブルクリックで Neovim を開くランチャー `~/Applications/OpenInNeovim.app` を生成 |
| fzf キーバインド | `$(brew --prefix)/opt/fzf/install` を rc 非改変オプション付きで実行 |
| `mise run tmux-init` | TPM (Tmux Plugin Manager) をインストール |
| `mise run codex-init` | Codex の dotfiles プロファイル設定を雛形 (`agents/codex/dotfiles.config.toml.example`) から生成 |
| `pre-commit install` | pre-commit フックをリポジトリに設定 |
| `mise trust` | `mise/config.toml` を信頼 |
| `mise run mcp-sync` | MCP サーバーを Claude Code と Codex に登録（失敗しても後続は続ける） |
| `mise run brew-sync` | Brewfile にないインストール済みパッケージを y/N 確認のうえ追記 |
| `mise run brew-check` | Brewfile の配布終了パッケージ・非公式 tap を検出して失敗させ、Brewfile 外の残留物・リンク切れを警告 |
| `mise run doctor` | リンク状態が `symlinks.txt` どおりかを点検（差があれば setup を失敗させる） |

セットアップ後の手動作業:

- tmux を起動し `Ctrl-b I` (Shift+i) でプラグイン (resurrect / continuum / vim-tmux-navigator 等) を取得
- Codex を起動し `/hooks` で `~/.codex/hooks.json` の hook を trust する (trust するまで hook は動かない。hook を追加・変更したときも同じ)
- Finder で対象ファイルを選択 → `Cmd+I` → 「このアプリケーションで開く」を `OpenInNeovim` に変更 → 「すべてを変更...」で拡張子ごとに固定。複数フォルダ (デスクトップ / 書類 等) で毎回 TCC プロンプトが出るのが煩わしい場合は、システム設定 → プライバシーとセキュリティ → フルディスクアクセスに `OpenInNeovim.app` を追加

各ステップは `mise run brew` / `mise run link` のように個別にも実行できます（詳細は後述の「タスク一覧」参照）。

### Windows (WSL2) / Linux

Windows は WSL2 (Ubuntu + Linuxbrew) で動かします。手順は [docs/WINDOWS.md](docs/WINDOWS.md) を参照。WSL 内でも同じ `mise run setup` が動き、macOS 専用のステップ (`macos-defaults` / `macos-app`) と cask は自動でスキップされます。Windows 専用の設定 (winget での WezTerm 導入等) は `windows/` に隔離していて、macOS には影響しません。

なお、`git/.gitconfig` は `merge.conflictstyle = zdiff3` を使用するため Git 2.35.0 以降を前提としています（Homebrew の git を使っていれば問題ありません）。

## タスク一覧

```bash
mise tasks  # 利用可能なタスク一覧を表示
```

| コマンド | 説明 |
| --------- | ------ |
| `mise run setup` | 新マシンのセットアップを一括実行（冪等・再実行可） |
| `mise run link` | シンボリックリンクを作成 |
| `mise run unlink` | シンボリックリンクを削除 |
| `mise run doctor` | リンク状態を点検（`symlinks.txt` との差があれば終了コード 1。スキルのディレクトリの管理外エントリは情報として表示。読み取り専用） |
| `mise run brew` | Brewfileの全パッケージをインストールし、古い依存パッケージを更新 |
| `mise run brew-add xxx` | パッケージを追加・インストール |
| `mise run brew-add-cask xxx` | Caskを追加・インストール |
| `mise run brew-sync` | Brewfile にないインストール済みパッケージを y/N 確認のうえ追記（非公式 tap のパッケージは対象外） |
| `mise run brew-check` | Brewfile の配布終了パッケージ・非公式 tap と、Brewfile 外の残留物・リンク切れを検出 |
| `mise run nvim-update` | ヘッドレスで `:Lazy sync` を実行し `lazy-lock.json` の PR を作成（`main` で実行） |
| `mise run lazy-commit` | nvim で更新後、`lazy-lock.json` のみをコミットして PR を作成（`main` で実行） |
| `mise run macos-app` | Finder ダブルクリックで Neovim を開くランチャー .app を `~/Applications` に生成 |
| `mise run macos-defaults` | macOS defaults を適用（キーリピート高速化 / Caps Lock と Control の入れ替え / Caps Lock で「あ/A」切り替え / Finder / スクリーンショット / .DS_Store 抑止 / Dock / ホットコーナー / WezTerm の press-and-hold 無効化） |
| `mise run claude-json-migrate` | `~/.claude.json` をこのリポジトリへのリンクから実ファイルに戻す（旧構成のマシンで 1 回だけ。Claude Code を終了してから実行。Chrome 拡張を使う場合は Chrome も終了） |
| `mise run mcp-sync` | MCP サーバー定義の正本 `agents/mcp/servers.json` を Claude Code（user スコープ）と Codex に登録（`--dry-run` で表示のみ） |

## パッケージ管理の使い分け

Homebrew / mise / プロジェクトのどれで管理するかは [docs/TOOLCHAIN.md](docs/TOOLCHAIN.md) を参照。

## プラグインの版固定と更新

起動時に実行される zsh (sheldon)・tmux (TPM) プラグインと lazy.nvim 本体は、ブランチ先頭ではなくタグ・コミットで固定している。更新するときは、各リポジトリの最新リリースタグのうち公開から 2 日以上たったものを選ぶ（`git ls-remote --tags <URL>` で確認）。

| 対象 | 固定場所 | 更新手順 |
| --- | --- | --- |
| zsh プラグイン | `sheldon/plugins.toml` の `rev`（コメントはタグ） | タグのコミット SHA を `rev` とコメントに書く。`git ls-remote <URL> '<タグ>' '<タグ>^{}'` を実行し、`^{}` の行があればその SHA、なければ（軽量タグ）タグ本体の SHA を使う。次のシェル起動時に `sheldon source` が再取得する（すぐ反映するなら `sheldon lock --update`） |
| tmux プラグイン | `tmux/tmux.conf` の `@plugin '<user>/<repo>#<タグ>'` | タグを書き換え、`~/.config/tmux/plugins/<repo>` を削除して tmux で prefix + I。TPM は `git clone -b` で取得するためタグ・ブランチのみで、SHA は指定できない |
| TPM 本体 | `mise.toml` の `tmux-init` の `tpm_rev`（SHA）と、`tmux.conf` の `tmux-plugins/tpm#<タグ>` | 両方を同じ版に揃える。導入済みの `~/.config/tmux/plugins/tpm` は `git -C ... fetch origin` のあと `git -C ... checkout <SHA>` で切り替える |
| lazy.nvim 本体 | `nvim/lazy-lock.json` の `lazy.nvim` | `mise run nvim-update` で更新される。新規マシンの初回取得でこのコミットが使われる |

既に導入済みのマシンの tmux プラグイン・TPM は、上記の手順をとらない限り今のコミットのまま変わらない。

## マシンローカル設定

マシン固有の設定（会社マシンのプロキシ、社用エイリアス、認証情報等）は git 追跡外のファイルに置きます。dotfiles 本体を汚さずに、マシンごとの差分を吸収できます。

| ファイル              | 役割                                                                                          |
| --------------------- | --------------------------------------------------------------------------------------------- |
| `~/.zshrc.local`      | zsh のマシン固有設定。存在すれば `.zshrc` の末尾で自動的に source される                      |
| `~/.gitconfig.local`  | Git のユーザー名・メールアドレス・認証情報等。`.gitconfig` の `[include]` から読み込まれる    |
| `~/.gitconfig.work`   | 仕事用リポジトリ向けの user 設定。`.gitconfig` の `[includeIf "gitdir:..."]` から読み込まれる |
| `~/.ssh/config.local` | SSH のホスト定義（サーバー名・IP・ユーザー名等）。`ssh/config` の先頭で `Include` される      |

### ~/.zshrc.local の例

```zsh
# 会社マシン固有の設定
export HTTP_PROXY="http://proxy.example.com:8080"
alias work-vpn='sudo openconnect vpn.example.com'
```

### ~/.gitconfig.local の例

```gitconfig
[user]
  name = Your Name
  email = you@example.com
```

### ~/.gitconfig.work の例

仕事用の org ディレクトリを clone したら、`git/.gitconfig` の `[includeIf]` のコメントを外し、パスを実態に合わせた上で `~/.gitconfig.work` を作成します。対象ディレクトリ配下のリポジトリでは自動的にこちらの設定が優先されます。

```gitconfig
[user]
  email = you@work.example.com
```

## 主要ツール

### エディタ

- **Neovim** - メインエディタ（lazy.nvimでプラグイン管理）

### ターミナル

- **WezTerm** - GPUアクセラレーション対応ターミナル
- **tmux** - ターミナルマルチプレクサ（ペイン分割・セッション永続化）
- **Starship** - カスタマイズ可能なプロンプト
- **Zsh + sheldon** - シェル環境

#### tmux 主要キーバインド

prefix キーは `Ctrl-b` (デフォルト)。以下は prefix を押した後のキー。

| キー                  | 動作                                                         |
| --------------------- | ------------------------------------------------------------ |
| `\|`                  | ペイン縦分割（カレントディレクトリ引き継ぎ）                 |
| `-`                   | ペイン横分割（カレントディレクトリ引き継ぎ）                 |
| `c`                   | 新規ウィンドウ（カレントディレクトリ引き継ぎ）               |
| `H` / `J` / `K` / `L` | ペインを5セル分リサイズ                                      |
| `r`                   | 設定リロード                                                 |
| `I`                   | TPM プラグインインストール                                   |
| `Ctrl-s`              | tmux-resurrect でセッション保存                              |
| `Ctrl-r`              | tmux-resurrect でセッション復元                              |
| `[`                   | コピーモード開始（vi キーバインド、`v` で選択 `y` でコピー） |

prefix 不要のキー (vim-tmux-navigator):

| キー           | 動作                                        |
| -------------- | ------------------------------------------- |
| `Ctrl-h/j/k/l` | Neovim split と tmux ペインをシームレス移動 |

#### シェル関数 / abbreviation

| コマンド | 展開先 / 動作                                                       |
| -------- | ------------------------------------------------------------------- |
| `cl`     | `clear`                                                             |
| `m`      | `midna`                                                             |
| `mr`     | `midna --resume` (過去セッションを選んで再開)                       |
| `midna`  | `pi` を起動 (alias なので展開されない)                              |
| `t`      | `tmux` (素の起動)                                                   |
| `tm`     | 既存セッションがあれば fzf で選択して attach、なければ新規作成      |
| `tma`    | 全 tmux セッションを WezTerm の新しいタブで一気に attach            |
| `tk`     | `tmux kill-session`                                                 |
| `tka`    | `tmux kill-server`                                                  |
| `tkr`    | tmux-resurrect の `last` リンクを削除（次回起動時の自動復元を断つ） |

### 開発ツール

- **mise** - 複数言語のバージョン管理
- **lazygit** - TUI Git クライアント
- **delta** - git diff の見やすいページャー
- **fzf** - ファジーファインダー（fd 連携で高速なファイル検索）
- **ripgrep** - 高速テキスト検索
- **ghq** - リポジトリ管理
- **zoxide** - 頻度ベースのディレクトリジャンプ（`z` コマンド）
- **eza** - モダンな `ls` 代替（git 状態表示付き）
- **bat** - シンタックスハイライト付き `cat` 代替
- **fd** - 高速な `find` 代替
- **jq** - JSON プロセッサ
- **leaf** - ターミナルで動く Markdown プレビューア

### リンター / フォーマッター

- **selene** - Lua
- **shellcheck** - Shell
- **jsonlint** - JSON
- **markdownlint** - Markdown
- **typos** - スペルチェック（全ファイル）
- **gitleaks** - シークレット検出（全ファイル）
- **stylua** - Lua formatter
- **shfmt** - Shell formatter
- **prettier** - JSON/YAML/Markdown formatter
- **taplo** - TOML formatter

## トラブルシューティング

### miseのtrust エラー

```text
Config files ... are not trusted. Trust them with `mise trust`.
```

miseはセキュリティのため、Git管理下の設定ファイルを明示的に信頼する必要があります。
`mise run setup` 実行時に自動で trust されますが、個別に実行する場合は以下の通りです。

```bash
mise trust ~/src/github.com/kenshin-morioka/dotfiles/mise/config.toml
```

### pre-commitフックの設定

`mise run setup` 実行時に自動で設定されますが、個別に実行する場合は以下の通りです。
全リポジトリ共通ゲートの `core.hooksPath` があると `pre-commit install` は拒否されるため、その実行に限り空にします。

```bash
GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=core.hooksPath GIT_CONFIG_VALUE_0= pre-commit install
```
