# Dotfiles リポジトリ固有ルール

## シンボリックリンク構成

このリポジトリのファイルは `mise run link` により本番パスにシンボリックリンクされている。
**ファイルの編集は即座にシステムに反映される**ことを常に意識すること。

### シンボリックリンク対応を忘れてはいけない操作

- **設定ファイルの追加・移動・削除**時は、必ず `symlinks.txt` を確認・更新すること
- ファイルをリネームした場合、古いシンボリックリンクが残るため `mise run unlink && mise run link` が必要になることを伝えること
- ディレクトリ単位でリンクされているもの（nvim, wezterm, mise, atuin, sheldon, act, flipper, github-copilot, cowsay, git/hooks, agents/checklists, agents/hooks, agents/claude/agents, agents/codex/rules）は、配下にファイルを追加するだけで自動的にリンク先に反映される
- `symlinks.txt` で元ファイル末尾が `*` の行（スキル）は配下のエントリを個別にリンクする。スキルを追加した場合は `mise run link` の再実行が必要

### ホーム配下のリンク一覧

対応表の正本は `symlinks.txt`（`<リンク先>:<元ファイル>`）。グローバルルール（`agents/AGENTS.md`）には一覧を書かず、`symlinks.txt` とここを参照する。

- `~/.claude/skills/<name>` と `~/.agents/skills/<name>` は `agents/skills/` のスキルをスキル単位でリンク。`~/.claude/skills/synced/` だけは Claude Code 管理の実ディレクトリでリンク対象外
- 各エージェントのグローバルルール（Claude Code・Codex・pi・Antigravity）は、すべて `agents/AGENTS.md` を指す
- `~/.claude.json` はリンクせず、各マシンの実ファイルのまま使う（機密を含み、Claude Code がリンク先と同じ場所に一時ファイルを作るため）。旧構成のリンクは `mise run claude-json-migrate` で実ファイルに戻す
- `agents/claude/settings.json` は agents 側で追跡する（他のマシンで clone したときに hook 等の設定をすぐ使えるようにするため）

## AI エージェント設定（agents/）

AI エージェントの設定はすべて `agents/` に置く。`agents/` は非公開リポジトリ `kenshin-morioka/agents` の git submodule。Claude Code と Codex で共有するものは直下、ツール固有のものは `agents/claude/` / `agents/codex/` に置く。

- `agents/AGENTS.md` — 全プロジェクト共通ルール（各エージェントのグローバルルールの場所に直接リンク）
- `agents/skills/` — スキル。`~/.claude/skills/<name>` と `~/.agents/skills/<name>` にスキル単位でリンクされる
- `agents/` 配下を変更したら、submodule 側でコミット・push して PR をマージする。その後このリポジトリでブランチを作り、`git submodule update --remote agents` で参照コミットを最新の main に更新してコミットし、PR を出す
- クローン直後は `git submodule update --init` が必要（`mise run setup` に含まれる）
- `agents/checklists/` — セルフレビューチェックリスト（`~/.claude/checklists`）
- `agents/hooks/` — Claude Code / Codex 共有の hook スクリプト（`~/.claude/hooks` と `~/.codex/hooks` の両方にディレクトリ単位でリンク）。両ツールとも hook の入力 JSON（`tool_name` / `tool_input.command` / `cwd`）と exit 2 によるブロックが同じ形式なので、スクリプトを共有する。登録は各ツールの設定（`agents/claude/settings.json`、`agents/codex/hooks.json`）で行う
- `agents/claude/` — Claude Code 固有（`settings.json`, subagent, statusline）。`~/.claude/` 配下にリンクされる
- `agents/pi/` — pi 固有（`settings.json` と `extensions/` を `~/.pi/agent/` にリンク。方針は `docs/PI_AGENT.md`）。共有 hook は `~/.claude/hooks` 経由で参照する（`~/.pi/agent/hooks/` を作ると旧形式の移行警告が出る）
- `agents/codex/` — Codex 固有（`hooks.json`・`rules/` を `~/.codex/` 配下にリンク。`rules/default.rules` には Codex の TUI で許可したコマンドが追記される）。`dotfiles.config.toml`（`~/.codex/dotfiles.config.toml`、`codex --profile dotfiles` が読む）は Codex が hook の trust 状態を書き込むため追跡外で、雛形 `dotfiles.config.toml.example` から `mise run codex-init` で生成する。雛形に入れたい設定変更は `.example` 側に書く
- `agents/antigravity/` — Antigravity CLI（`agy`）固有。`hooks.json` を `~/.gemini/config/hooks.json` にリンクする。共有 hook は `~/.claude/hooks` の `antigravity_adapter.sh` 経由で呼ぶ（agy は hook の入出力の形式が違うため）。`~/.gemini/antigravity-cli/settings.json` は agy が書き直すためリンクせず、`permissions.deny` だけを `agents/antigravity/sync_permissions.sh` で `agents/claude/settings.json` の deny から生成する
- `agents/mcp/servers.json` — MCP サーバー定義の正本（Claude Code の `mcpServers` 形式、文字列中の `$HOME` は反映時に展開）。どのツールも設定ファイルに自動生成の内容を書き込むためリンクせず、`mise run mcp-sync` で Claude Code（user スコープ）・Codex・Antigravity CLI に登録する。pi は対象外

## pre-commit フック

コミット時に、lint・秘密情報の検出・追跡禁止ファイルの検査が自動で走る（一覧は `.pre-commit-config.yaml`）。失敗したら出力に従って直す。lint の規約や追跡禁止ファイルは、ここには書かない。

- **relink**: pull (post-merge)・ブランチ切り替え (post-checkout) 後に `mise run link` を実行し、新規スキル等のリンクを反映する。worktree では実行しない

## 変更時に連動して更新が必要なもの

以下の対応を忘れないこと。関連する変更を行った場合は、必ずセットで更新すること。

- **全プロジェクト共通ルールを hook / permissions に移したとき** → `agents/hooks/` にスクリプトを置き、`agents/claude/settings.json`・`agents/codex/hooks.json`・`agents/antigravity/hooks.json` に登録する。Codex 側は登録後に `/hooks` で trust が必要。`agents/claude/settings.json` の deny を変えたら `agents/antigravity/sync_permissions.sh` を実行する
- **新しいツール導入時** → 管理元は `docs/TOOLCHAIN.md` に従う。Homebrew 管理なら `homebrew/Brewfile` に追加（`mise run brew-add` 使用）、言語製のグローバル CLI なら `mise/config.toml` に `npm:` 等のバックエンドで追加する
- **言語ランタイムのバージョン変更時** → `mise/config.toml` を更新する
- **シンボリックリンク対象の追加・変更時** → `symlinks.txt` を更新する。特定 OS 専用のものは `[macos]` `[linux]` `[wsl]` 見出し以降に置く
- **OS 固有の設定・ツールの追加時** → 他 OS に影響しないよう出し分ける（Brewfile は `if OS.mac?`、mise は `os = [...]`、シェルは `uname` / `scripts/platform.sh` で判定）。Windows ホスト側のものは `windows/` に置く（手順は `docs/WINDOWS.md`）
- **zsh エイリアス・abbreviation 追加時** → `docs/CHEATSHEET.md` への記載を検討する
- **Neovim プラグイン追加時** → `nvim/lua/extensions/` 配下に設定ファイルを作成し、キーバインドがあれば `docs/CHEATSHEET.md` に追記する

## ファイル編集時の注意

### コメント

- コメントは原則書かない。処理の説明・使い方・引数の説明・節見出しは書かない（分かりづらい処理は、コメントではなくコード側を直す）
- 例外は、コードからは知り得ない背景（外部ツールの不具合の回避、順序の制約、その値を選んだ理由など）だけ。必要最低限の長さで書く
- プラグイン・パッケージの一行説明は書いてよい

### Lua ファイル（nvim/）

- nvim の設定は lazy.nvim のプラグイン管理構造（`lua/extensions/` 配下）に従うこと

### Brewfile（homebrew/Brewfile）

- パッケージ追加は `mise run brew-add <名前>` または `mise run brew-add-cask <名前>` を使用すること
- 直接 Brewfile を手動編集した場合は `brew bundle --file=homebrew/Brewfile` で整合性を確認すること
