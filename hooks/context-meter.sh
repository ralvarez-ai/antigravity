#!/usr/bin/env bash
# PostInvocation · flat handler
#
# Records context, delta, output, and timestamp once per model invocation from
# transcriptPath so context-checkpoint.sh never parses the transcript on tool calls.
set -uo pipefail

# shellcheck source=lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

readonly METER_CONFIG_FILENAME="context-checkpoint.json"
readonly METER_STATE_SUBDIR="state/context-meter"
readonly DEFAULT_TAIL_LINES=4000

payload=$(cat)
conv_id=$(jq -r '.conversationId // empty' <<<"$payload" 2>/dev/null)
transcript=$(jq -r '.transcriptPath // empty' <<<"$payload" 2>/dev/null)
[[ -n $conv_id && -f ${transcript:-} ]] || exit 0

cfg_dir=$(agy_config_dir)
cfg_file="$cfg_dir/$METER_CONFIG_FILENAME"
tail_lines=$DEFAULT_TAIL_LINES
if [[ -f $cfg_file ]]; then
  configured_tail=$(jq -r '.tail_lines // empty' "$cfg_file" 2>/dev/null)
  [[ $configured_tail =~ ^[0-9]+$ ]] && tail_lines=$configured_tail
fi

line=$(tail -n "$tail_lines" "$transcript" 2>/dev/null \
  | grep -F '"input_tokens"' \
  | tail -n 1 \
  | jq -r '[((.input_tokens // 0) + (.cache_read_tokens // 0)), (.output_tokens // 0)] | @tsv' 2>/dev/null)

[[ -n $line ]] || exit 0
context=${line%%$'\t'*}
output=${line##*$'\t'}
[[ $context =~ ^[0-9]+$ && $output =~ ^[0-9]+$ ]] || exit 0

safe_id=$(agy_sanitize_id "$conv_id")
state_dir="$cfg_dir/$METER_STATE_SUBDIR"
mkdir -p "$state_dir"
file="$state_dir/context-$safe_id"

previous=0
if [[ -f $file ]]; then
  previous=$(cut -d' ' -f1 "$file" 2>/dev/null)
  [[ $previous =~ ^[0-9]+$ ]] || previous=0
fi

delta=$((context - previous))
(( delta < 0 )) && delta=0

printf '%s %s %s %s\n' "$context" "$delta" "$output" "$(date +%s)" >"$file"
exit 0
