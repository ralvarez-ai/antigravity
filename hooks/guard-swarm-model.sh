#!/usr/bin/env bash
# PreToolUse · matcher: swarm
#
# Prevent agents from switching a live swarm member's or coordinator's model
# mid-session via swarm action="model", which invalidates the prompt prefix cache.
set -uo pipefail

payload=$(cat)
tool=$(jq -r '.toolCall.name // empty' <<<"$payload" 2>/dev/null)
[[ $tool == swarm ]] || exit 0

action=$(jq -r '.toolCall.args.action // empty' <<<"$payload" 2>/dev/null)
[[ $action == model ]] || exit 0

jq -n '{
  decision: "deny",
  reason: "Blocked swarm model switch mid-session (action=\"model\"). Changing a live agent'\''s model invalidates its prompt prefix cache; spawn a new worker or start a new session instead."
}'
exit 0
