# Dotfiles リポジトリ固有ルール

## シンボリックリンク構成

このリポジトリのファイルは `mise run link` により本番パスにシンボリックリンクされている。
**ファイルの編集は即座にシステムに反映される**ことを常に意識すること。

### シンボリックリンク対応を忘れてはいけない操作

- **設定ファイルの追加・移動・削除**時は、必ず `symlinks.txt` を確認・更新すること
- ファイルをリネームした場合、古いシンボリックリンクが残るため `mise run unlink && mise run link` が必要になることを伝えること
- ディレクトリ単位でリンクされているもの（nvim, wezterm, mise, atuin, sheldon, act, flipper, github-copilot, cowsay, agents/checklists, agents/hooks, agents/claude/agents）は、配下にファイルを追加するだけで自動的にリンク先に反映される
- `symlinks.txt` で元ファイル末尾が `*` の行（スキル）は配下のエントリを個別にリンクする。スキルを追加した場合は `mise run link` の再実行が必要

### ホーム配下のリンク一覧

対応表の正本は `symlinks.txt`（`<リンク先>:<元ファイル>`）。グローバルルール（`agents/AGENTS.md`）には一覧を書かず、`symlinks.txt` とここを参照する。

- `~/.claude/skills/<name>` と `~/.agents/skills/<name>` は `agents/skills/` のスキルをスキル単位でリンク。`~/.claude/skills/synced/` だけは Claude Code 管理の実ディレクトリでリンク対象外
- `~/.claude/CLAUDE.md`・`~/.codex/AGENTS.md`・`~/.pi/agent/AGENTS.md` はすべて `agents/AGENTS.md` を指す
- `~/.claude.json` はリンクせず、各マシンの実ファイルのまま使う（機密を含み、Claude Code がリンク先と同じ場所に一時ファイルを作るため）。旧構成のリンクは `mise run claude-json-migrate` で実ファイルに戻す
- `agents/claude/settings.json` は agents 側で追跡する（他のマシンで clone したときに hook 等の設定をすぐ使えるようにするため）

## AI エージェント設定（agents/）

AI エージェントの設定はすべて `agents/` に置く。`agents/` は非公開リポジトリ `kenshin-morioka/agents` の git submodule。Claude Code と Codex で共有するものは直下、ツール固有のものは `agents/claude/` / `agents/codex/` に置く。

- `agents/AGENTS.md` — 全プロジェクト共通ルール（`~/.codex/AGENTS.md`・`~/.claude/CLAUDE.md`・`~/.pi/agent/AGENTS.md` に直接リンク）
- `agents/skills/` — スキル。`~/.claude/skills/<name>` と `~/.agents/skills/<name>` にスキル単位でリンクされる
- `agents/` 配下を変更したら、submodule 側でコミット・push して PR をマージする。その後このリポジトリでブランチを作り、`git submodule update --remote agents` で参照コミットを最新の main に更新してコミットし、PR を出す
- クローン直後は `git submodule update --init` が必要（`mise run setup` に含まれる）
- `agents/checklists/` — セルフレビューチェックリスト（`~/.claude/checklists`）
- `agents/hooks/` — Claude Code / Codex 共有の hook スクリプト（`~/.claude/hooks` と `~/.codex/hooks` の両方にディレクトリ単位でリンク）。両ツールとも hook の入力 JSON（`tool_name` / `tool_input.command` / `cwd`）と exit 2 によるブロックが同じ形式なので、スクリプトを共有する。登録は各ツールの設定（`agents/claude/settings.json`、`~/.codex/hooks.json`）で行う
- `agents/claude/` — Claude Code 固有（`settings.json`, subagent, statusline）。`~/.claude/` 配下にリンクされる
- `agents/pi/` — pi 固有（`settings.json` と `extensions/` を `~/.pi/agent/` にリンク。方針は `docs/PI_AGENT.md`）。共有 hook は `~/.claude/hooks` 経由で参照する（`~/.pi/agent/hooks/` を作ると旧形式の移行警告が出る）
- `agents/codex/` — Codex 固有。`dotfiles.config.toml`（`~/.codex/dotfiles.config.toml`、`codex --profile dotfiles` が読む）は Codex が hook の trust 状態を書き込むため追跡外で、雛形 `dotfiles.config.toml.example` から `mise run codex-init` で生成する。雛形に入れたい設定変更は `.example` 側に書く
- `agents/mcp/servers.json` — MCP サーバー定義の正本（Claude Code の `mcpServers` 形式、文字列中の `$HOME` は反映時に展開）。両ツールとも設定ファイルに自動生成の内容を書き込むためリンクせず、`mise run mcp-sync` で Claude Code（user スコープ）と Codex に登録する。pi は対象外

## pre-commit フック

このリポジトリには以下の pre-commit フックが設定されている。コミット前に自動実行される。

- **typos**: スペルチェック（`.typos.toml` で除外設定あり）
- **selene**: Lua リンター（nvim 配下の `.lua` ファイル対象）
- **shellcheck**: シェルスクリプトリンター
- **jsonlint**: JSON バリデーション
- **markdownlint**: Markdown リンター（`.markdownlint.json` でルール設定あり）
- **gitleaks**: シークレット検出
- **trailing-whitespace / end-of-file-fixer**: 空白・改行修正
- **check-yaml**: YAML バリデーション
- **check-added-large-files**: 大きなファイルの混入防止
- **relink**: pull (post-merge)・ブランチ切り替え (post-checkout) 後に `mise run link` を実行し、新規スキル等のリンクを反映する。worktree では実行しない

## .gitignore で管理対象外のファイル

以下のファイルは意図的にgit追跡対象外にしている。**絶対に .gitignore から除外しないこと。**

- `agents/` 配下のローカル専用ファイル（`codex/dotfiles.config.toml`、`hooks/*.disabled` 等）— submodule 側の `.gitignore` で除外
- `git/.gitconfig.local` — Git認証情報等のローカル設定

## 変更時に連動して更新が必要なもの

以下の対応を忘れないこと。関連する変更を行った場合は、必ずセットで更新すること。

- **キーバインド追加・変更時** → `docs/CHEATSHEET.md` を必ず同時に更新する
- **全プロジェクト共通ルールを hook / permissions に移したとき** → `agents/hooks/` にスクリプトを置き、`agents/claude/settings.json` に登録する。`~/.codex/hooks.json`（git 追跡外）への登録手順は PR 本文に書く。Codex 側は登録後に `/hooks` で trust が必要
- **新しいツール導入時** → 管理元は `docs/TOOLCHAIN.md` に従う。Homebrew 管理なら `homebrew/Brewfile` に追加（`mise run brew-add` 使用）、言語製のグローバル CLI なら `mise/config.toml` に `npm:` 等のバックエンドで追加する
- **言語ランタイムのバージョン変更時** → `mise/config.toml` を更新する
- **シンボリックリンク対象の追加・変更時** → `symlinks.txt` を更新する。特定 OS 専用のものは `[macos]` `[linux]` `[wsl]` 見出し以降に置く
- **OS 固有の設定・ツールの追加時** → 他 OS に影響しないよう出し分ける（Brewfile は `if OS.mac?`、mise は `os = [...]`、シェルは `uname` / `scripts/platform.sh` で判定）。Windows ホスト側のものは `windows/` に置く（手順は `docs/WINDOWS.md`）
- **zsh エイリアス・abbreviation 追加時** → `docs/CHEATSHEET.md` への記載を検討する
- **Neovim プラグイン追加時** → `nvim/lua/extensions/` 配下に設定ファイルを作成し、キーバインドがあれば `docs/CHEATSHEET.md` に追記する

## ファイル編集時の注意

### Lua ファイル（nvim/, wezterm/）

- selene リンターを通過すること
- nvim の設定は lazy.nvim のプラグイン管理構造（`lua/extensions/` 配下）に従うこと

### シェルスクリプト（zsh/）

- shellcheck を通過すること

### Markdown ファイル

- markdownlint を通過すること
- コードブロックには言語指定を付けること（MD040）
- コードブロックの前後には空行を入れること（MD031）
- リストのインデントは2スペース（MD007）

### Brewfile（homebrew/Brewfile）

- パッケージ追加は `mise run brew-add <名前>` または `mise run brew-add-cask <名前>` を使用すること
- 直接 Brewfile を手動編集した場合は `brew bundle --file=homebrew/Brewfile` で整合性を確認すること

## 検証

変更後は、変更内容に応じた lint・設定ファイルの検証・動作確認を行う。
コミット前には上記の pre-commit フックが通ることを確認する。
