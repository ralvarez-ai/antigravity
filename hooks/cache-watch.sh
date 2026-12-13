#!/usr/bin/env bash
# PreInvocation · flat handler
#
# Warn and block once per idle episode when the prompt cache has likely expired
# based on plan/model TTL constants in cache-watch.json. Resending immediately
# proceeds and accepts the cold rebuild; /clear starts a fresh thread instead.
set -uo pipefail

payload=$(cat)
invocation=$(jq -r '.invocationNum // 0' <<<"$payload" 2>/dev/null)
[[ $invocation == "0" ]] || exit 0

conv_id=$(jq -r '.conversationId // empty' <<<"$payload" 2>/dev/null)
[[ -n $conv_id ]] || exit 0

model_name=$(jq -r '.modelName // empty' <<<"$payload" 2>/dev/null)
cfg_dir=${ANTIGRAVITY_CONFIG_DIR:-$HOME/.gemini/config}
cfg_file="$cfg_dir/cache-watch.json"

resolve_ttl() {
  if [[ ${CACHE_TTL_SECONDS:-} =~ ^[0-9]+$ ]]; then
    echo "$CACHE_TTL_SECONDS"
    return
  fi

  local norm=${model_name,,}
  norm=${norm// /-}

  local plan=${ANTIGRAVITY_PLAN:-}
  local default_ttl=300
  if [[ -f $cfg_file ]]; then
    if [[ -z $plan ]]; then
      plan=$(jq -r '.default_plan // "max"' "$cfg_file" 2>/dev/null)
    fi
    default_ttl=$(jq -r '.default_ttl_seconds // 300' "$cfg_file" 2>/dev/null)
  fi
  [[ -n $plan ]] || plan=max

  if [[ $norm == *claude* ]]; then
    if [[ -f $cfg_file ]]; then
      local claude_ttl
      claude_ttl=$(jq -r --arg p "${plan,,}" '.plans[$p].claude_ttl_seconds // empty' "$cfg_file" 2>/dev/null)
      if [[ $claude_ttl =~ ^[0-9]+$ ]]; then
        echo "$claude_ttl"
        return
      fi
    fi
    case ${plan,,} in
      pro|api) echo 300; return ;;
      *)       echo 3600; return ;;
    esac
  fi

  if [[ -f $cfg_file && -n $norm ]]; then
    local matched
    matched=$(jq -r --arg m "$norm" '
      (.models // {})
      | to_entries
      | map(select($m | contains(.key | ascii_downcase)))
      | sort_by(-(.key | length))
      | .[0].value // empty
    ' "$cfg_file" 2>/dev/null)
    if [[ $matched =~ ^[0-9]+$ ]]; then
      echo "$matched"
      return
    fi
  fi

  [[ $default_ttl =~ ^[0-9]+$ ]] && echo "$default_ttl" || echo 300
}

safe_id=${conv_id//[^a-zA-Z0-9._-]/_}
state_dir="$cfg_dir/state/cache-watch"
state_file="$state_dir/$safe_id"
now=$(date +%s)

if [[ ! -f $state_file ]]; then
  mkdir -p "$state_dir"
  printf '%s\n' "$now" >"$state_file"
  exit 0
fi

last_stamp=$(<"$state_file")
if [[ ! $last_stamp =~ ^[0-9]+$ ]]; then
  printf '%s\n' "$now" >"$state_file"
  exit 0
fi

ttl=$(resolve_ttl)
idle=$((now - last_stamp))
if (( idle <= ttl )); then
  printf '%s\n' "$now" >"$state_file"
  exit 0
fi

episode="$state_dir/block-$safe_id-$last_stamp"
if [[ -f $episode ]]; then
  printf '%s\n' "$now" >"$state_file"
  exit 0
fi

: >"$episode"
idle_min=$((idle / 60))
ttl_min=$((ttl / 60))
label=${model_name:-current model}

jq -n --argjson im "$idle_min" --argjson tm "$ttl_min" --arg model "$label" '{
  injectSteps: [
    {
      errorMessage: {
        userMessage: ("Cache likely expired (" + ($im | tostring) + "m idle, TTL " + ($tm | tostring) + "m for " + $model + "). Prompt was not sent: run /clear to start clean, or resend to continue and rebuild.")
      }
    }
  ],
  terminationBehavior: "terminate"
}'
exit 0
