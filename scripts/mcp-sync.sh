#!/usr/bin/env bash
# MCP サーバー定義の正本 (agents/mcp/servers.json) を Claude Code (user スコープ)・Codex・Antigravity CLI (agy) に反映する。
# - 正本は Claude Code の mcpServers 形式。文字列中の $HOME は反映時に展開する
# - どのツールも設定ファイルに自動生成の内容を書き込むため、ファイルは上書きせず各 CLI の登録コマンドで反映する
# - 既に同じ定義なら何もしない。正本にないサーバーは削除せず報告だけする
# - 登録し直すと既存の設定が失われる次の場合は、更新せず差分と手順を表示する
#   - Claude Code の HTTP・SSE 等の stdio 以外のサーバー: claude mcp remove が保存済みの OAuth トークンも消す
#   - Codex の登録済みサーバー: codex mcp add が [mcp_servers.<name>] を丸ごと書き直し、手動の設定 (enabled_tools 等) が消える
#   - agy の登録済みサーバー: agy mcp add が mcpServers.<name> を丸ごと書き直し、手動の設定 (enabledTools・disabled 等) が消える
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
# 手順の案内用 (どのディレクトリで実行しても dotfiles のタスクを呼べるようにする)
rerun="mise -C $(printf %q "$root") run mcp-sync"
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
  local cfg="${CLAUDE_CONFIG_DIR:-$HOME}/.claude.json" registered='{}' name def old current desired action changed=0
  if [ -f "$cfg" ] && ! registered=$(jq '.mcpServers // {}' "$cfg"); then
    echo "  ❌ claude: $cfg を読めないため Claude Code をスキップします"
    failed=1
    return
  fi
  # 空ファイルだと jq は何も出力しないため、空の定義として扱う
  [ -n "$registered" ] || registered='{}'
  local norm="({type: \"stdio\"} + .) | $strip"
  while IFS= read -r name <&3; do
    def=$(jq -c --arg n "$name" '.[$n]' <<<"$servers")
    old=$(jq -c --arg n "$name" '.[$n] // empty' <<<"$registered")
    desired=$(jq -cS "$norm" <<<"$def")
    current=""
    [ -z "$old" ] || current=$(jq -cS "$norm" <<<"$old")
    action=$(plan "$current" "$desired")
    [ "$action" != 変更なし ] || continue
    changed=1
    echo "  claude: $action $name$(diff_note "$current" "$desired")"
    if [ "$action" = 更新 ] && [ "$(jq -r .type <<<"$current")" != stdio ]; then
      echo "    ⚠️  登録し直すと OAuth トークンが消えるため更新しません。反映するには claude mcp remove -s user $name && $rerun を実行し、/mcp で再ログインしてください"
      continue
    fi
    [ "$dry_run" = false ] || continue
    # add-json は同名のサーバーがあると失敗するため、更新時は削除してから登録し直す
    if [ "$action" = 更新 ] && ! claude mcp remove -s user "$name" >/dev/null; then
      echo "  ❌ claude: $name の削除に失敗しました"
      failed=1
      continue
    fi
    if ! claude mcp add-json -s user "$name" "$def"; then
      failed=1
      if [ "$action" = 追加 ]; then
        echo "  ❌ claude: $name の登録に失敗しました"
      elif claude mcp add-json -s user "$name" "$old" >/dev/null; then
        echo "  ❌ claude: $name の更新に失敗したため、元の定義に戻しました"
      else
        echo "  ❌ claude: $name の更新に失敗し、元の定義にも戻せませんでした (削除された状態です)。正本を直して $rerun を実行してください"
      fi
      continue
    fi
    # Claude Code が保存しない項目が正本にあると、次回も「更新」になるため知らせる
    current=$(jq -cS --arg n "$name" ".mcpServers[\$n] // {} | $norm" "$cfg") || current=""
    [ "$current" = "$desired" ] ||
      echo "    ⚠️  登録内容が正本と一致しません$(diff_note "$current" "$desired")。Claude Code が保存しない項目なら正本から外してください"
  done 3< <(jq -r 'keys[]' <<<"$servers")
  [ "$changed" -eq 1 ] || echo "  ✅ claude: 変更なし"
  report_extra claude "$(jq -c 'keys' <<<"$registered")"
}

sync_codex() {
  if ! command -v codex >/dev/null 2>&1; then
    echo "  ⏭️  codex コマンドがないため Codex をスキップします"
    return
  fi
  local out registered name def unsupported current desired action changed=0 args arg answer
  # { サーバー名: transport } (codex mcp add が書く config.toml の [mcp_servers.<name>] に対応)
  if ! out=$(codex mcp list --json) || ! registered=$(jq 'map({(.name): .transport}) | add // {}' <<<"$out"); then
    echo "  ❌ codex: 登録済みのサーバーを取得できないため Codex をスキップします"
    failed=1
    return
  fi
  while IFS= read -r name <&3; do
    def=$(jq -c --arg n "$name" '.[$n]' <<<"$servers")
    unsupported=$(cli_unsupported "$def")
    if [ -n "$unsupported" ]; then
      changed=1
      echo "  ⚠️  codex: $name は Codex に反映できない項目 ($unsupported) を含むためスキップします"
      continue
    fi
    desired=$(jq -cS "if .type == \"http\" then {type: \"streamable_http\", url} else {type: \"stdio\", command, args, env} end | $strip" <<<"$def")
    # codex mcp add で書く項目だけを比べる (手動で足した cwd・env_vars 等は差分にしない)
    current=$(jq -cS --arg n "$name" ".[\$n] // empty | if .type == \"streamable_http\" then {type, url} else {type, command, args, env} end | $strip" <<<"$registered")
    action=$(plan "$current" "$desired")
    [ "$action" != 変更なし ] || continue
    changed=1
    echo "  codex: $action $name$(diff_note "$current" "$desired")"
    if [ "$action" = 更新 ]; then
      echo "    ⚠️  登録し直すと手動の設定 (enabled_tools 等) が消えるため更新しません。config.toml の [mcp_servers.$name] を直すか、手動の設定がなければ codex mcp remove $name && $rerun を実行してください"
      continue
    fi
    [ "$dry_run" = false ] || continue
    # OAuth 対応の HTTP サーバーは登録後にそのままブラウザでのログインが始まるため、確認してから登録する
    if jq -e '.type == "http"' <<<"$def" >/dev/null; then
      answer=""
      # 非対話実行では入力を待てないため登録しない
      [ -t 0 ] && { read -r -p "    ブラウザでの OAuth ログインが始まることがあります。登録しますか? [y/N] " answer || true; }
      if [[ ! "$answer" =~ ^[yY]$ ]]; then
        echo "    ⏭️  登録をスキップしました (対話端末で $rerun を実行すると登録できます)"
        continue
      fi
    fi
    args=()
    while IFS= read -r arg; do
      args+=("$arg")
    done < <(jq -r --arg n "$name" '
      if .type == "http" then $n, "--url", .url
      else $n, ((.env // {}) | to_entries[] | "--env", "\(.key)=\(.value)"), "--", .command, (.args // [])[] end' <<<"$def")
    if ! codex mcp add "${args[@]}"; then
      echo "  ❌ codex: $name の登録に失敗しました (OAuth のログインだけ失敗した場合は codex mcp login $name で再ログイン)"
      failed=1
    fi
  done 3< <(jq -r 'keys[]' <<<"$servers")
  [ "$changed" -eq 1 ] || echo "  ✅ codex: 変更なし"
  report_extra codex "$(jq -c 'keys' <<<"$registered")"
}

sync_agy() {
  if ! command -v agy >/dev/null 2>&1; then
    echo "  ⏭️  agy コマンドがないため Antigravity CLI をスキップします"
    return
  fi
  # グローバルの定義は ~/.gemini/config/mcp_config.json の mcpServers に保存される (https://antigravity.google/docs/mcp)
  local cfg="$HOME/.gemini/config/mcp_config.json" registered='{}' name def unsupported current desired action changed=0 args arg
  if [ -f "$cfg" ] && ! registered=$(jq '.mcpServers // {}' "$cfg"); then
    echo "  ❌ agy: $cfg を読めないため Antigravity CLI をスキップします"
    failed=1
    return
  fi
  # agy が最初に作る空ファイルだと jq は何も出力しないため、空の定義として扱う
  [ -n "$registered" ] || registered='{}'
  while IFS= read -r name <&3; do
    def=$(jq -c --arg n "$name" '.[$n]' <<<"$servers")
    unsupported=$(cli_unsupported "$def")
    if [ -n "$unsupported" ]; then
      changed=1
      echo "  ⚠️  agy: $name は Antigravity CLI に反映できない項目 ($unsupported) を含むためスキップします"
      continue
    fi
    # agy は HTTP サーバーの URL を serverUrl に保存する (url も別名として読む)
    desired=$(jq -cS "if .type == \"http\" then {serverUrl: .url} else {command, args, env} end | $strip" <<<"$def")
    # agy mcp add で書く項目だけを比べる (手動で足した enabledTools・disabled 等は差分にしない)
    current=$(jq -cS --arg n "$name" ".[\$n] // empty | if .serverUrl // .url then {serverUrl: (.serverUrl // .url)} else {command, args, env} end | $strip" <<<"$registered")
    action=$(plan "$current" "$desired")
    [ "$action" != 変更なし ] || continue
    changed=1
    echo "  agy: $action $name$(diff_note "$current" "$desired")"
    if [ "$action" = 更新 ]; then
      echo "    ⚠️  登録し直すと手動の設定 (enabledTools 等) が消えるため更新しません。$cfg の mcpServers.$name を直すか、手動の設定がなければ agy mcp remove $name && $rerun を実行してください"
      continue
    fi
    [ "$dry_run" = false ] || continue
    # オプションはサーバー名より前に置く (後ろに置くと agy が拒否する)。OAuth のログインは登録時には始まらず、agy の /mcp で行う
    args=()
    while IFS= read -r arg; do
      args+=("$arg")
    done < <(jq -r --arg n "$name" '
      if .type == "http" then "--type", "http", $n, .url
      else ((.env // {}) | to_entries[] | "--env", "\(.key)=\(.value)"), $n, "--", .command, (.args // [])[] end' <<<"$def")
    if ! agy mcp add "${args[@]}"; then
      echo "  ❌ agy: $name の登録に失敗しました"
      failed=1
    fi
  done 3< <(jq -r 'keys[]' <<<"$servers")
  [ "$changed" -eq 1 ] || echo "  ✅ agy: 変更なし"
  report_extra agy "$(jq -c 'keys' <<<"$registered")"
}

# codex mcp add / agy mcp add で指定できない項目を「a, b」の形で返す (すべて指定できれば空)。
# 指定できるのは stdio の command・args・env と HTTP の url で、改行を含まない文字列だけ
cli_unsupported() {
  jq -r '
    def str: type == "string" and (test("\n") | not);
    (if .type == "http" then keys - ["type", "url"]
    elif (.type // "stdio") == "stdio" then keys - ["type", "command", "args", "env"]
    else ["type=\(.type)"] end)
    + (if ((if .type == "http" then .url else .command end) | str and length > 0)
        and (.args // [] | type == "array" and all(str)) and (.env // {} | type == "object" and all(str))
      then [] else ["必須項目がない、文字列以外の値、または改行を含む値"] end)
    | join(", ")' <<<"$1"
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

# 更新時に差分のある項目名を「 (差分: a, b)」の形で返す (env 等の値は表示しない)
diff_note() {
  [ -n "$1" ] || return 0
  jq -rn --argjson a "$1" --argjson b "$2" '[$a + $b | keys[] | select($a[.] != $b[.])] | " (差分: \(join(", ")))"'
}

report_extra() {
  local tool="$1" names="$2" extra
  extra=$(jq -rn --argjson src "$servers" --argjson names "$names" '$names - ($src | keys) | join(", ")')
  [ -z "$extra" ] || echo "  ℹ️  $tool: 正本にないサーバー (削除しません): $extra"
}

sync_claude
sync_codex
sync_agy
exit "$failed"
