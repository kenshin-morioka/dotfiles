#!/usr/bin/env bash
# 登録し直すと既存の設定が失われる次の場合は、更新せず差分と手順を表示する
# - Claude Code の HTTP・SSE 等の stdio 以外のサーバー: claude mcp remove が保存済みの OAuth トークンも消す
# - Codex の登録済みサーバー: codex mcp add が [mcp_servers.<name>] を丸ごと書き直し、手動の設定 (enabled_tools 等) が消える
# - agy の登録済みサーバー: agy mcp add が mcpServers.<name> を丸ごと書き直し、手動の設定 (enabledTools・disabled 等) が消える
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
rerun_command="mise -C $(printf %q "$root") run mcp-sync"
if [ ! -f "$src" ]; then
  echo "⏭️  $src がないため MCP の同期をスキップします (submodule 未取得なら git submodule update --init)"
  exit 0
fi

echo "🔌 MCP サーバーを同期中...$([ "$dry_run" = false ] || echo ' (dry-run)')"
servers=$(jq --arg home "$HOME" '.mcpServers | if type == "object" then . else error("mcpServers がありません") end | walk(if type == "string" then gsub("\\$HOME(?![A-Za-z0-9_])"; $home) else . end)' "$src")
# CLI が補う既定値 (null・空配列・空オブジェクト) の有無を差分扱いしないよう、空の値を除いて比較する
drop_empty_fields_filter='with_entries(select(.value != null and .value != [] and .value != {}))'
failed=0

sync_claude() {
  if ! command -v claude >/dev/null 2>&1; then
    echo "  ⏭️  claude コマンドがないため Claude Code をスキップします"
    return
  fi
  local config_file="${CLAUDE_CONFIG_DIR:-$HOME}/.claude.json" registered='{}' name source_definition registered_definition current desired action changed=0
  if [ -f "$config_file" ] && ! registered=$(jq '.mcpServers // {}' "$config_file"); then
    echo "  ❌ claude: $config_file を読めないため Claude Code をスキップします"
    failed=1
    return
  fi
  # 空ファイルだと jq は何も出力しないため、空の定義として扱う
  [ -n "$registered" ] || registered='{}'
  local normalize_definition_filter="({type: \"stdio\"} + .) | $drop_empty_fields_filter"
  while IFS= read -r name <&3; do
    source_definition=$(jq -c --arg n "$name" '.[$n]' <<<"$servers")
    registered_definition=$(jq -c --arg n "$name" '.[$n] // empty' <<<"$registered")
    desired=$(jq -cS "$normalize_definition_filter" <<<"$source_definition")
    current=""
    [ -z "$registered_definition" ] || current=$(jq -cS "$normalize_definition_filter" <<<"$registered_definition")
    action=$(decide_sync_action "$current" "$desired")
    [ "$action" != 変更なし ] || continue
    changed=1
    echo "  claude: $action $name$(format_changed_fields "$current" "$desired")"
    if [ "$action" = 更新 ] && [ "$(jq -r .type <<<"$current")" != stdio ]; then
      echo "    ⚠️  登録し直すと OAuth トークンが消えるため更新しません。反映するには claude mcp remove -s user $name && $rerun_command を実行し、/mcp で再ログインしてください"
      continue
    fi
    [ "$dry_run" = false ] || continue
    # add-json は同名のサーバーがあると失敗するため、更新時は削除してから登録し直す
    if [ "$action" = 更新 ] && ! claude mcp remove -s user "$name" >/dev/null; then
      echo "  ❌ claude: $name の削除に失敗しました"
      failed=1
      continue
    fi
    if ! claude mcp add-json -s user "$name" "$source_definition"; then
      failed=1
      if [ "$action" = 追加 ]; then
        echo "  ❌ claude: $name の登録に失敗しました"
      elif claude mcp add-json -s user "$name" "$registered_definition" >/dev/null; then
        echo "  ❌ claude: $name の更新に失敗したため、元の定義に戻しました"
      else
        echo "  ❌ claude: $name の更新に失敗し、元の定義にも戻せませんでした (削除された状態です)。正本を直して $rerun_command を実行してください"
      fi
      continue
    fi
    current=$(jq -cS --arg n "$name" ".mcpServers[\$n] // {} | $normalize_definition_filter" "$config_file") || current=""
    [ "$current" = "$desired" ] ||
      echo "    ⚠️  登録内容が正本と一致しません$(format_changed_fields "$current" "$desired")。Claude Code が保存しない項目なら正本から外してください"
  done 3< <(jq -r 'keys[]' <<<"$servers")
  [ "$changed" -eq 1 ] || echo "  ✅ claude: 変更なし"
  report_unmanaged_servers claude "$(jq -c 'keys' <<<"$registered")"
}

sync_codex() {
  if ! command -v codex >/dev/null 2>&1; then
    echo "  ⏭️  codex コマンドがないため Codex をスキップします"
    return
  fi
  local out registered name source_definition unsupported_fields current desired action changed=0 args arg answer
  if ! out=$(codex mcp list --json) || ! registered=$(jq 'map({(.name): .transport}) | add // {}' <<<"$out"); then
    echo "  ❌ codex: 登録済みのサーバーを取得できないため Codex をスキップします"
    failed=1
    return
  fi
  while IFS= read -r name <&3; do
    source_definition=$(jq -c --arg n "$name" '.[$n]' <<<"$servers")
    unsupported_fields=$(list_unsupported_fields "$source_definition")
    if [ -n "$unsupported_fields" ]; then
      changed=1
      echo "  ⚠️  codex: $name は Codex に反映できない項目 ($unsupported_fields) を含むためスキップします"
      continue
    fi
    desired=$(jq -cS "if .type == \"http\" then {type: \"streamable_http\", url} else {type: \"stdio\", command, args, env} end | $drop_empty_fields_filter" <<<"$source_definition")
    # codex mcp add で書く項目だけを比べる (手動で足した cwd・env_vars 等は差分にしない)
    current=$(jq -cS --arg n "$name" ".[\$n] // empty | if .type == \"streamable_http\" then {type, url} else {type, command, args, env} end | $drop_empty_fields_filter" <<<"$registered")
    action=$(decide_sync_action "$current" "$desired")
    [ "$action" != 変更なし ] || continue
    changed=1
    echo "  codex: $action $name$(format_changed_fields "$current" "$desired")"
    if [ "$action" = 更新 ]; then
      echo "    ⚠️  登録し直すと手動の設定 (enabled_tools 等) が消えるため更新しません。config.toml の [mcp_servers.$name] を直すか、手動の設定がなければ codex mcp remove $name && $rerun_command を実行してください"
      continue
    fi
    [ "$dry_run" = false ] || continue
    # OAuth 対応の HTTP サーバーは登録後にそのままブラウザでのログインが始まるため、確認してから登録する
    if jq -e '.type == "http"' <<<"$source_definition" >/dev/null; then
      answer=""
      [ -t 0 ] && { read -r -p "    ブラウザでの OAuth ログインが始まることがあります。登録しますか? [y/N] " answer || true; }
      if [[ ! "$answer" =~ ^[yY]$ ]]; then
        echo "    ⏭️  登録をスキップしました (対話端末で $rerun_command を実行すると登録できます)"
        continue
      fi
    fi
    args=()
    while IFS= read -r arg; do
      args+=("$arg")
    done < <(jq -r --arg n "$name" '
      if .type == "http" then $n, "--url", .url
      else $n, ((.env // {}) | to_entries[] | "--env", "\(.key)=\(.value)"), "--", .command, (.args // [])[] end' <<<"$source_definition")
    if ! codex mcp add "${args[@]}"; then
      echo "  ❌ codex: $name の登録に失敗しました (OAuth のログインだけ失敗した場合は codex mcp login $name で再ログイン)"
      failed=1
    fi
  done 3< <(jq -r 'keys[]' <<<"$servers")
  [ "$changed" -eq 1 ] || echo "  ✅ codex: 変更なし"
  report_unmanaged_servers codex "$(jq -c 'keys' <<<"$registered")"
}

sync_agy() {
  if ! command -v agy >/dev/null 2>&1; then
    echo "  ⏭️  agy コマンドがないため Antigravity CLI をスキップします"
    return
  fi
  local config_file="$HOME/.gemini/config/mcp_config.json" registered='{}' name source_definition unsupported_fields current desired action changed=0 args arg
  if [ -f "$config_file" ] && ! registered=$(jq '.mcpServers // {}' "$config_file"); then
    echo "  ❌ agy: $config_file を読めないため Antigravity CLI をスキップします"
    failed=1
    return
  fi
  # agy が最初に作る空ファイルだと jq は何も出力しないため、空の定義として扱う
  [ -n "$registered" ] || registered='{}'
  while IFS= read -r name <&3; do
    source_definition=$(jq -c --arg n "$name" '.[$n]' <<<"$servers")
    unsupported_fields=$(list_unsupported_fields "$source_definition")
    if [ -n "$unsupported_fields" ]; then
      changed=1
      echo "  ⚠️  agy: $name は Antigravity CLI に反映できない項目 ($unsupported_fields) を含むためスキップします"
      continue
    fi
    # agy は HTTP サーバーの URL を serverUrl に保存する (url も別名として読む)
    desired=$(jq -cS "if .type == \"http\" then {serverUrl: .url} else {command, args, env} end | $drop_empty_fields_filter" <<<"$source_definition")
    # agy mcp add で書く項目だけを比べる (手動で足した enabledTools・disabled 等は差分にしない)
    current=$(jq -cS --arg n "$name" ".[\$n] // empty | if .serverUrl // .url then {serverUrl: (.serverUrl // .url)} else {command, args, env} end | $drop_empty_fields_filter" <<<"$registered")
    action=$(decide_sync_action "$current" "$desired")
    [ "$action" != 変更なし ] || continue
    changed=1
    echo "  agy: $action $name$(format_changed_fields "$current" "$desired")"
    if [ "$action" = 更新 ]; then
      echo "    ⚠️  登録し直すと手動の設定 (enabledTools 等) が消えるため更新しません。$config_file の mcpServers.$name を直すか、手動の設定がなければ agy mcp remove $name && $rerun_command を実行してください"
      continue
    fi
    [ "$dry_run" = false ] || continue
    # オプションはサーバー名より前に置く (後ろに置くと agy が拒否する)。OAuth のログインは登録時には始まらず、agy の /mcp で行う
    args=()
    while IFS= read -r arg; do
      args+=("$arg")
    done < <(jq -r --arg n "$name" '
      if .type == "http" then "--type", "http", $n, .url
      else ((.env // {}) | to_entries[] | "--env", "\(.key)=\(.value)"), $n, "--", .command, (.args // [])[] end' <<<"$source_definition")
    if ! agy mcp add "${args[@]}"; then
      echo "  ❌ agy: $name の登録に失敗しました"
      failed=1
    fi
  done 3< <(jq -r 'keys[]' <<<"$servers")
  [ "$changed" -eq 1 ] || echo "  ✅ agy: 変更なし"
  report_unmanaged_servers agy "$(jq -c 'keys' <<<"$registered")"
}

# 各 CLI で指定できるのは stdio の command・args・env と HTTP の url で、改行を含まない文字列だけ
list_unsupported_fields() {
  jq -r '
    def is_single_line_string: type == "string" and (test("\n") | not);
    (if .type == "http" then keys - ["type", "url"]
    elif (.type // "stdio") == "stdio" then keys - ["type", "command", "args", "env"]
    else ["type=\(.type)"] end)
    + (if ((if .type == "http" then .url else .command end) | is_single_line_string and length > 0)
        and (.args // [] | type == "array" and all(is_single_line_string)) and (.env // {} | type == "object" and all(is_single_line_string))
      then [] else ["必須項目がない、文字列以外の値、または改行を含む値"] end)
    | join(", ")' <<<"$1"
}

decide_sync_action() {
  local current="$1" desired="$2"
  if [ -z "$current" ]; then
    echo 追加
  elif [ "$current" = "$desired" ]; then
    echo 変更なし
  else
    echo 更新
  fi
}

format_changed_fields() {
  [ -n "$1" ] || return 0
  jq -rn --argjson a "$1" --argjson b "$2" '[$a + $b | keys[] | select($a[.] != $b[.])] | " (差分: \(join(", ")))"'
}

report_unmanaged_servers() {
  local tool="$1" names="$2" unmanaged_servers
  unmanaged_servers=$(jq -rn --argjson src "$servers" --argjson names "$names" '$names - ($src | keys) | join(", ")')
  [ -z "$unmanaged_servers" ] || echo "  ℹ️  $tool: 正本にないサーバー (削除しません): $unmanaged_servers"
}

sync_claude
sync_codex
sync_agy
exit "$failed"
