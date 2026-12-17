#!/usr/bin/env bash
# PreInvocation · flat handler
#
# Warn and block once per idle episode when the prompt cache has likely expired
# based on plan/model TTL constants in cache-watch.json. Resending immediately
# proceeds and accepts the cold rebuild; /clear starts a fresh thread instead.
set -uo pipefail

# shellcheck source=lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

readonly CACHE_CONFIG_FILENAME="cache-watch.json"
readonly CACHE_STATE_SUBDIR="state/cache-watch"
readonly EPISODE_PREFIX="block-"
readonly DEFAULT_PLAN="max"
readonly FALLBACK_TTL_SECONDS=300
readonly PRO_FALLBACK_TTL_SECONDS=300
readonly MAX_FALLBACK_TTL_SECONDS=3600
readonly SECONDS_PER_MINUTE=60
readonly FIRST_INVOCATION="0"

payload=$(cat)
conv_id=$(jq -r '.conversationId // empty' <<<"$payload" 2>/dev/null)
[[ -n $conv_id ]] || exit 0

safe_id=$(agy_sanitize_id "$conv_id")
state_dir="$(agy_config_dir)/$CACHE_STATE_SUBDIR"
state_file="$state_dir/$safe_id"
now=$(date +%s)

reset_state() {
  mkdir -p "$state_dir"
  printf '%s\n' "$now" >"$state_file"
}

# Invoked on PostInvocation with --reset: an agent response refreshes the TTL.
if [[ ${1:-} == "--reset" ]]; then
  reset_state
  exit 0
fi

invocation=$(jq -r '.invocationNum // 0' <<<"$payload" 2>/dev/null)
if [[ $invocation != "$FIRST_INVOCATION" ]]; then
  reset_state
  exit 0
fi

model_name=$(jq -r '.modelName // empty' <<<"$payload" 2>/dev/null)
cfg_dir=$(agy_config_dir)
cfg_file="$cfg_dir/$CACHE_CONFIG_FILENAME"

resolve_ttl() {
  if [[ ${CACHE_TTL_SECONDS:-} =~ ^[0-9]+$ ]]; then
    echo "$CACHE_TTL_SECONDS"
    return
  fi

  local norm=${model_name,,}
  norm=${norm// /-}

  local plan=${ANTIGRAVITY_PLAN:-}
  local default_ttl=$FALLBACK_TTL_SECONDS
  if [[ -f $cfg_file ]]; then
    [[ -n $plan ]] || plan=$(jq -r --arg d "$DEFAULT_PLAN" '.default_plan // $d' "$cfg_file" 2>/dev/null)
    default_ttl=$(jq -r --argjson d "$FALLBACK_TTL_SECONDS" '.default_ttl_seconds // $d' "$cfg_file" 2>/dev/null)
  fi
  [[ -n $plan ]] || plan=$DEFAULT_PLAN

  if [[ -f $cfg_file && -n $norm ]]; then
    local matched
    matched=$(jq -r --arg m "$norm" --arg p "${plan,,}" '
      . as $root
      | (($root.models // {})
        | to_entries
        | map((.key | ascii_downcase) as $k | select($m | contains($k)))
        | sort_by(-(.key | length))
        | .[0].value) as $entry
      | if ($entry | type) == "object" then
          if ($entry.uses_plan // false) then
            ($root.plans[$p].ttl_seconds // empty)
          else
            ($entry.ttl_seconds // empty)
          end
        elif ($entry | type) == "number" then
          $entry
        else
          empty
        end
    ' "$cfg_file" 2>/dev/null)
    if [[ $matched =~ ^[0-9]+$ ]]; then
      echo "$matched"
      return
    fi
  fi

  if [[ $norm == *claude* ]]; then
    case ${plan,,} in
      pro|api) echo "$PRO_FALLBACK_TTL_SECONDS"; return ;;
      *)       echo "$MAX_FALLBACK_TTL_SECONDS"; return ;;
    esac
  fi

  [[ $default_ttl =~ ^[0-9]+$ ]] && echo "$default_ttl" || echo "$FALLBACK_TTL_SECONDS"
}

if [[ ! -f $state_file ]]; then
  reset_state
  exit 0
fi

last_stamp=$(<"$state_file")
if [[ ! $last_stamp =~ ^[0-9]+$ ]]; then
  reset_state
  exit 0
fi

ttl=$(resolve_ttl)
idle=$((now - last_stamp))
if (( idle <= ttl )); then
  reset_state
  exit 0
fi

episode="$state_dir/${EPISODE_PREFIX}${safe_id}-${last_stamp}"
if [[ -f $episode ]]; then
  reset_state
  exit 0
fi

: >"$episode"
idle_min=$((idle / SECONDS_PER_MINUTE))
ttl_min=$((ttl / SECONDS_PER_MINUTE))
label=${model_name:-current model}

agy_terminate_with_error "Cache likely expired (${idle_min}m idle, TTL ${ttl_min}m for ${label}). Prompt was not sent: run /clear to start clean, or resend to continue and rebuild."
exit 0
