#!/usr/bin/env bash
# PreToolUse · matcher: run_command|read_file|write_file|edit_file|invoke_subagent
#
# Asks for confirmation once per context threshold per conversation so the user
# can /compact or /clear cleanly instead of letting context grow unchecked.
set -uo pipefail

# shellcheck source=lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

readonly CHECKPOINT_CONFIG_FILENAME="context-checkpoint.json"
readonly CHECKPOINT_STATE_SUBDIR="state/context-meter"
readonly DEFAULT_TIERS="150000 200000 400000 600000"
readonly ACK_PREFIX="ack-"
readonly TOKENS_PER_K=1000

payload=$(cat)
conv_id=$(jq -r '.conversationId // empty' <<<"$payload" 2>/dev/null)
[[ -n $conv_id ]] || exit 0

cfg_dir=$(agy_config_dir)
state_dir="$cfg_dir/$CHECKPOINT_STATE_SUBDIR"
safe_id=$(agy_sanitize_id "$conv_id")
file="$state_dir/context-$safe_id"
[[ -f $file ]] || exit 0

read -r context delta _output _stamp <"$file" || exit 0
[[ $context =~ ^[0-9]+$ ]] || exit 0
[[ ${delta:-} =~ ^[0-9]+$ ]] || delta=0

tiers_str=$DEFAULT_TIERS
if [[ -n ${CONTEXT_TIERS:-} ]]; then
  tiers_str=$CONTEXT_TIERS
elif [[ -f "$cfg_dir/$CHECKPOINT_CONFIG_FILENAME" ]]; then
  cfg_tiers=$(jq -r '(.tiers // []) | map(tostring) | join(" ")' "$cfg_dir/$CHECKPOINT_CONFIG_FILENAME" 2>/dev/null)
  [[ -n $cfg_tiers ]] && tiers_str=$cfg_tiers
fi

tier=0
for candidate in $tiers_str; do
  [[ $candidate =~ ^[0-9]+$ ]] || continue
  if (( context >= candidate )); then
    tier=$candidate
  fi
done
(( tier > 0 )) || exit 0

marker="$state_dir/${ACK_PREFIX}${safe_id}-${tier}"
[[ -f $marker ]] && exit 0
: >"$marker"

tier_k=$((tier / TOKENS_PER_K))
agy_ask_tool "Context crossed ${tier_k}k: it is at ${context} tokens (+${delta} this turn). Continue with this context, or stop and /compact or /clear to start clean?"
exit 0
