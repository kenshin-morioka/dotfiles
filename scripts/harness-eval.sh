#!/bin/bash

set -euo pipefail

tasks=${1:?tasks.tsv を指定してください}
label=${2:-$(git rev-parse --short HEAD 2>/dev/null || echo run)}
tool=${HARNESS_EVAL_TOOL:-claude}
case "$tool" in
  claude | codex) ;;
  *)
    echo "error: HARNESS_EVAL_TOOL は claude か codex を指定してください (指定値: $tool)" >&2
    exit 1
    ;;
esac
model=${HARNESS_EVAL_MODEL:-}
extra_args=${HARNESS_EVAL_ARGS:-}

results_dir="$(cd "$(dirname "$0")" && pwd)/harness-eval"
mkdir -p "$results_dir"
result_csv="$results_dir/$label-$(date +%Y%m%d%H%M%S).csv"
echo "label,task,pass,input_tokens,cache_creation,cache_read,output_tokens,cost_usd,duration_ms" > "$result_csv"

passed_count=0
total_count=0
while IFS=$'\t' read -r id prompt expect; do
  [[ -z "$id" || "$id" == \#* ]] && continue
  # expect が空だと grep -E "" が常にマッチして全タスク合格になるため、不備のある行は止める
  if [[ -z "$prompt" || -z "$expect" ]]; then
    echo "error: タスク '$id' に prompt または expect がありません" >&2
    exit 1
  fi
  total_count=$((total_count + 1))

  # shellcheck disable=SC2086  # extra_args は意図的に単語分割する
  # </dev/null: claude -p / codex exec が while ループの stdin (tasks.tsv) を読んでしまうのを防ぐ
  # codex exec --json は JSONL なので、最後の agent_message と turn.completed の usage を claude -p と同じ形に揃える
  if [ "$tool" = "codex" ]; then
    response_json=$(codex exec --json --skip-git-repo-check ${model:+--model "$model"} $extra_args "$prompt" 2>/dev/null </dev/null \
      | jq -s '{
          is_error: (map(select(.type == "turn.failed")) | length > 0),
          result: ((map(select(.type == "item.completed" and .item.type == "agent_message")) | last | .item.text) // ""),
          usage: ((map(select(.type == "turn.completed")) | last | .usage) // {}
            | {input_tokens: ((.input_tokens // 0) - (.cached_input_tokens // 0) - (.cache_write_input_tokens // 0)),
               cache_creation_input_tokens: (.cache_write_input_tokens // 0),
               cache_read_input_tokens: (.cached_input_tokens // 0),
               output_tokens: (.output_tokens // 0)}),
          total_cost_usd: 0, duration_ms: 0
        }' 2>/dev/null || echo "{}")
  else
    response_json=$(claude -p "$prompt" --output-format json ${model:+--model "$model"} $extra_args 2>/dev/null </dev/null || echo "{}")
  fi
  result=$(echo "$response_json" | jq -r '.result // ""')

  pass=0
  # jq の // は false も既定値に倒すため、== で判定する
  if [ "$(echo "$response_json" | jq -r 'if .is_error == false then "ok" else "ng" end')" = "ok" ] && grep -qE "$expect" <<<"$result"; then
    pass=1
    passed_count=$((passed_count + 1))
  fi

  echo "$response_json" | jq -r --arg l "$label" --arg t "$id" --arg p "$pass" \
    '[$l, $t, $p, (.usage.input_tokens // 0), (.usage.cache_creation_input_tokens // 0), (.usage.cache_read_input_tokens // 0), (.usage.output_tokens // 0), (.total_cost_usd // 0), (.duration_ms // 0)] | @csv' >> "$result_csv"
  echo "[$id] pass=$pass loaded=$(echo "$response_json" | jq -r '((.usage.input_tokens // 0) + (.usage.cache_creation_input_tokens // 0) + (.usage.cache_read_input_tokens // 0))') cost=$(echo "$response_json" | jq -r '.total_cost_usd // 0')"
done < "$tasks"

echo "== $label: $passed_count/$total_count passed, 合計 cost $(tail -n +2 "$result_csv" | awk -F, '{s += $8} END {printf "%.4f", s}') USD -> $result_csv"
