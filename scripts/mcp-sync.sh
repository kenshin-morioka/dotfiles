#!/usr/bin/env bash
# MCP サーバー定義の正本 (agents/mcp/servers.json) を Claude Code (user スコープ) と Codex に反映する。
# - 正本は Claude Code の mcpServers 形式。文字列中の $HOME は反映時に展開する
# - 両ツールとも設定ファイルに自動生成の内容を書き込むため、ファイルは上書きせず各 CLI の登録コマンドで反映する
# - 既に同じ定義なら何もしない。正本にないサーバーは削除せず報告だけする
# 使い方: mcp-sync.sh [--dry-run]  (--dry-run は変更内容を表示するだけで反映しない)
set -euo pipefail

dry_run=false
case "${1:-}" in
  "") ;;
  --dry-run) dry_run=true ;;
  *)
    echo "usage: $0 [--dry-run]" >&2
    exit 2
    ;;
esac

root="${MISE_PROJECT_ROOT:-$(cd "$(dirname "$0")/.." && pwd)}"
src="$root/agents/mcp/servers.json"
if [ ! -f "$src" ]; then
  echo "⏭️  $src がないため MCP の同期をスキップします (submodule 未取得なら git submodule update --init)"
  exit 0
fi

echo "🔌 MCP サーバーを同期中...$([ "$dry_run" = false ] || echo ' (dry-run)')"
# { サーバー名: 定義 }
servers=$(jq --arg home "$HOME" '.mcpServers | if type == "object" then . else error("mcpServers がありません") end | walk(if type == "string" then gsub("\\$HOME(?![A-Za-z0-9_])"; $home) else . end)' "$src")
# CLI が補う既定値 (null・空配列・空オブジェクト) の有無を差分扱いしないよう、空の値を除いて比較する
strip='with_entries(select(.value != null and .value != [] and .value != {}))'
failed=0

sync_claude() {
  if ! command -v claude >/dev/null 2>&1; then
    echo "  ⏭️  claude コマンドがないため Claude Code をスキップします"
    return
  fi
  # user スコープは ~/.claude.json (CLAUDE_CONFIG_DIR 指定時はその直下の .claude.json) の mcpServers に保存される
  local cfg="${CLAUDE_CONFIG_DIR:-$HOME}/.claude.json" registered='{}' name def current desired action changed=0
  [ ! -f "$cfg" ] || registered=$(jq '.mcpServers // {}' "$cfg")
  local norm="({type: \"stdio\"} + .) | $strip"
  while IFS= read -r name <&3; do
    def=$(jq -c --arg n "$name" '.[$n]' <<<"$servers")
    desired=$(jq -cS "$norm" <<<"$def")
    current=$(jq -cS --arg n "$name" ".[\$n] // empty | $norm" <<<"$registered")
    action=$(plan "$current" "$desired")
    [ "$action" != 変更なし ] || continue
    changed=1
    echo "  claude: $action $name"
    if [ "$dry_run" = true ]; then
      echo "    $def"
      continue
    fi
    # add-json は同名のサーバーがあると失敗するため、更新時は削除してから登録し直す
    if [ "$action" = 更新 ] && ! claude mcp remove -s user "$name" >/dev/null; then
      echo "  ❌ claude: $name の削除に失敗しました"
      failed=1
      continue
    fi
    if ! claude mcp add-json -s user "$name" "$def"; then
      echo "  ❌ claude: $name の登録に失敗しました"
      failed=1
    fi
  done 3< <(jq -r 'keys[]' <<<"$servers")
  [ "$changed" -eq 1 ] || echo "  ✅ claude: 変更なし"
  report_extra claude "$(jq -c 'keys' <<<"$registered")"
}

sync_codex() {
  if ! command -v codex >/dev/null 2>&1; then
    echo "  ⏭️  codex コマンドがないため Codex をスキップします"
    return
  fi
  local registered name def unsupported current desired action changed=0 args arg
  # { サーバー名: transport } (codex mcp add が書く config.toml の [mcp_servers.<name>] に対応)
  registered=$(codex mcp list --json | jq 'map({(.name): .transport}) | add // {}')
  while IFS= read -r name <&3; do
    def=$(jq -c --arg n "$name" '.[$n]' <<<"$servers")
    # codex mcp add で指定できる項目 (stdio: command・args・env、HTTP: url) だけを扱う
    unsupported=$(jq -r '
      if .type == "http" then keys - ["type", "url"]
      elif (.type // "stdio") == "stdio" then keys - ["type", "command", "args", "env"]
      else ["type=\(.type)"] end | join(", ")' <<<"$def")
    if [ -n "$unsupported" ]; then
      echo "  ⚠️  codex: $name は Codex に反映できない項目 ($unsupported) を含むためスキップします"
      continue
    fi
    desired=$(jq -cS "if .type == \"http\" then {type: \"streamable_http\", url} else {type: \"stdio\", command, args, env} end | $strip" <<<"$def")
    current=$(jq -cS --arg n "$name" ".[\$n] // empty | $strip" <<<"$registered")
    action=$(plan "$current" "$desired")
    [ "$action" != 変更なし ] || continue
    changed=1
    echo "  codex: $action $name"
    if [ "$dry_run" = true ]; then
      echo "    $def"
      continue
    fi
    args=()
    while IFS= read -r arg; do
      args+=("$arg")
    done < <(jq -r --arg n "$name" '
      if .type == "http" then $n, "--url", .url
      else $n, ((.env // {}) | to_entries[] | "--env", "\(.key)=\(.value)"), "--", .command, (.args // [])[] end' <<<"$def")
    # codex mcp add は同名のサーバーを上書きし、他のサーバーの定義は残す。
    # OAuth 対応の HTTP サーバーは登録後にそのままブラウザでのログインを始める
    if ! codex mcp add "${args[@]}"; then
      echo "  ❌ codex: $name の登録に失敗しました (OAuth のログインだけ失敗した場合は codex mcp login $name で再ログイン)"
      failed=1
    fi
  done 3< <(jq -r 'keys[]' <<<"$servers")
  [ "$changed" -eq 1 ] || echo "  ✅ codex: 変更なし"
  report_extra codex "$(jq -c 'keys' <<<"$registered")"
}

# 正本の各サーバーについて、現在の定義 (なければ空) と比べて 追加 / 更新 / 変更なし を返す
plan() {
  local current="$1" desired="$2"
  if [ -z "$current" ]; then
    echo 追加
  elif [ "$current" = "$desired" ]; then
    echo 変更なし
  else
    echo 更新
  fi
}

report_extra() {
  local tool="$1" names="$2" extra
  extra=$(jq -rn --argjson src "$servers" --argjson names "$names" '$names - ($src | keys) | join(", ")')
  [ -z "$extra" ] || echo "  ℹ️  $tool: 正本にないサーバー (削除しません): $extra"
}

sync_claude
sync_codex
exit "$failed"
