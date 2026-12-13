#!/usr/bin/env bash
# PreInvocation · flat handler
#
# Lock each conversationId to its initial modelName (which includes thinking
# level, e.g. "Gemini 4 Hydrogen (High)"). Switching models or thinking effort
# mid-session breaks the prompt prefix cache and forces a cold re-read.
set -uo pipefail

payload=$(cat)
conv_id=$(jq -r '.conversationId // empty' <<<"$payload" 2>/dev/null)
model_name=$(jq -r '.modelName // empty' <<<"$payload" 2>/dev/null)

[[ -n $conv_id && -n $model_name ]] || exit 0

safe_id=${conv_id//[^a-zA-Z0-9._-]/_}
cfg_dir=${ANTIGRAVITY_CONFIG_DIR:-$HOME/.gemini/config}
state_dir="$cfg_dir/state/model-lock"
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

jq -n --arg locked "$locked_model" --arg current "$model_name" '{
  injectSteps: [
    {
      errorMessage: {
        userMessage: ("Blocked: model or thinking effort changed mid-session (" + $locked + " -> " + $current + "). Switching breaks the prompt prefix cache; switch back to " + $locked + " or start a new session with /clear.")
      }
    }
  ],
  terminationBehavior: "terminate"
}'
exit 0
