#!/usr/bin/env bash
# PreInvocation · flat handler
#
# Lock each conversationId to its initial modelName (which includes thinking
# level, e.g. "Gemini 4 Hydrogen (High)"). Switching models or thinking effort
# mid-session breaks the prompt prefix cache and forces a cold re-read.
set -uo pipefail

# shellcheck source=lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

readonly MODEL_LOCK_STATE_SUBDIR="state/model-lock"
readonly ORCHESTRATOR_MODEL="gemini-pro-orchestrator-neon"
readonly ORCHESTRATOR_WORKER_MODEL="gemini-flash-worker-agy"

payload=$(cat)
conv_id=$(jq -r '.conversationId // empty' <<<"$payload" 2>/dev/null)
model_name=$(jq -r '.modelName // empty' <<<"$payload" 2>/dev/null)

[[ -n $conv_id && -n $model_name ]] || exit 0

safe_id=$(agy_sanitize_id "$conv_id")
state_dir="$(agy_config_dir)/$MODEL_LOCK_STATE_SUBDIR"
lock_file="$state_dir/$safe_id"

if [[ ! -f $lock_file ]]; then
  mkdir -p "$state_dir"
  printf '%s\n' "$model_name" >"$lock_file"
  exit 0
fi

locked_model=$(<"$lock_file")
if [[ -z $locked_model ]]; then
  printf '%s\n' "$model_name" >"$lock_file"
  exit 0
fi

[[ $model_name == "$locked_model" ]] && exit 0

# The orchestrator delegates turns to its worker model under the same
# conversationId; allow that handoff without treating it as a user switch.
if [[ $locked_model == "$ORCHESTRATOR_MODEL" && $model_name == "$ORCHESTRATOR_WORKER_MODEL" ]]; then
  exit 0
fi

agy_terminate_with_error "Blocked: model or thinking effort changed mid-session (${locked_model} -> ${model_name}). Switching breaks the prompt prefix cache; switch back to ${locked_model} or start a new session with /clear."
exit 0
