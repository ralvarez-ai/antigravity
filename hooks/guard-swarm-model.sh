#!/usr/bin/env bash
# PreToolUse · matcher: swarm
#
# Prevent agents from switching a live swarm member's or coordinator's model
# mid-session via swarm action="model", which invalidates the prompt prefix cache.
set -uo pipefail

# shellcheck source=lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

readonly SWARM_TOOL_NAME="swarm"
readonly BLOCKED_SWARM_ACTION="model"

payload=$(cat)
tool=$(jq -r '.toolCall.name // empty' <<<"$payload" 2>/dev/null)
[[ $tool == "$SWARM_TOOL_NAME" ]] || exit 0

action=$(jq -r '.toolCall.args.action // empty' <<<"$payload" 2>/dev/null)
[[ $action == "$BLOCKED_SWARM_ACTION" ]] || exit 0

agy_deny_tool "Blocked swarm model switch mid-session (action=\"${BLOCKED_SWARM_ACTION}\"). Changing a live agent's model invalidates its prompt prefix cache; spawn a new worker or start a new session instead."
exit 0
