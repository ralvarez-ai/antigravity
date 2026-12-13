#!/usr/bin/env bash
# Shared constants and helpers for Antigravity guardrail hooks.

readonly AGY_DEFAULT_CONFIG_SUBPATH=".gemini/config"
readonly AGY_TERMINATION_TERMINATE="terminate"
readonly AGY_DECISION_DENY="deny"
readonly AGY_DECISION_ASK="ask"

agy_config_dir() {
  printf '%s\n' "${ANTIGRAVITY_CONFIG_DIR:-$HOME/$AGY_DEFAULT_CONFIG_SUBPATH}"
}

agy_sanitize_id() {
  local raw=$1
  printf '%s\n' "${raw//[^a-zA-Z0-9._-]/_}"
}

agy_terminate_with_error() {
  local message=$1
  jq -n --arg msg "$message" --arg term "$AGY_TERMINATION_TERMINATE" '{
    injectSteps: [
      {
        errorMessage: {
          userMessage: $msg
        }
      }
    ],
    terminationBehavior: $term
  }'
}

agy_deny_tool() {
  local reason=$1
  jq -n --arg decision "$AGY_DECISION_DENY" --arg reason "$reason" '{
    decision: $decision,
    reason: $reason
  }'
}

agy_ask_tool() {
  local reason=$1
  jq -n --arg decision "$AGY_DECISION_ASK" --arg reason "$reason" '{
    decision: $decision,
    reason: $reason
  }'
}
