#!/usr/bin/env bash
# PreInvocation · flat handler
#
# Fires before each model call. Debounced to invocationNum == 0 so it injects
# at most once per turn when an automated poll, timer, or scheduled task wakes
# the agent.
set -uo pipefail

payload=$(cat)
invocation=$(jq -r '.invocationNum // 0' <<<"$payload" 2>/dev/null)
[[ $invocation == "0" ]] || exit 0

prompt=$(jq -r '.lastUserInput // empty' <<<"$payload" 2>/dev/null)
[[ $prompt =~ (task-notification|\[loop|scheduled[[:space:]]task|wakeup|timer[[:space:]]fired|cron[[:space:]]triggered) ]] || exit 0

jq -n '{
  injectSteps: [
    {
      systemMessage: {
        systemMessage: "Poll or automated report: answer in <=5 lines with the state (total, done, failed, ETA). Do not repeat logs, the plan, or what you already said."
      }
    }
  ],
  terminationBehavior: ""
}'
exit 0
