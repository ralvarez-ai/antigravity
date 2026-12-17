#!/usr/bin/env bash
# Smoke tests for Antigravity hooks and config scripts in a throwaway dir.
#
#   scripts/selftest.sh
set -uo pipefail

cd "$(dirname "$0")/.." || exit 1
export ANTIGRAVITY_CONFIG_DIR=$(mktemp -d)
trap 'rm -rf "$ANTIGRAVITY_CONFIG_DIR"' EXIT

pass=0
fail=0

expect() {
  local name=$1 want=$2 got=$3
  if [[ $got == "$want" ]]; then
    printf '  ok    %s\n' "$name"
    pass=$((pass + 1))
  else
    printf '  FAIL  %s (expected %s, got %s)\n' "$name" "$want" "$got"
    fail=$((fail + 1))
  fi
}

decision() {
  local out
  out=$(cat)
  if [[ -z $out ]]; then
    echo allow
    return
  fi
  jq -r '.decision // "allow"' <<<"$out" 2>/dev/null || echo allow
}

injects() {
  local out
  out=$(cat)
  if [[ -z $out ]]; then
    echo allow
    return
  fi
  jq -r 'if (.injectSteps | length) > 0 then "context" else "allow" end' <<<"$out" 2>/dev/null || echo allow
}

termination() {
  local out
  out=$(cat)
  if [[ -z $out ]]; then
    echo allow
    return
  fi
  jq -r '.terminationBehavior // "allow"' <<<"$out" 2>/dev/null || echo allow
}

# PreToolUse transcript read guard
got=$(printf '{"toolCall":{"name":"read_file","args":{"Path":"/tmp/claude-1000/x/tasks/a1.output"}}}' | hooks/guard-transcript-reads.sh | decision)
expect "read_file of a .output: denies" deny "$got"

got=$(printf '{"toolCall":{"name":"read_file","args":{"Path":"/home/u/.gemini/antigravity-cli/conversations/abc/transcript.jsonl"}}}' | hooks/guard-transcript-reads.sh | decision)
expect "read_file of Antigravity transcript: denies" deny "$got"

got=$(printf '{"toolCall":{"name":"run_command","args":{"CommandLine":"cat /tmp/claude-1000/x/tasks/a1.output | tail -3"}}}' | hooks/guard-transcript-reads.sh | decision)
expect "cat of a .output: denies" deny "$got"

got=$(printf '{"toolCall":{"name":"run_command","args":{"CommandLine":"grep -c ERROR /tmp/claude-1000/x/tasks/a1.output | head -20"}}}' | hooks/guard-transcript-reads.sh | decision)
expect "bounded grep of .output: allows" allow "$got"

got=$(printf '{"toolCall":{"name":"read_file","args":{"Path":"src/main.py"}}}' | hooks/guard-transcript-reads.sh | decision)
expect "read_file of a normal file: allows" allow "$got"

# PreToolUse noise read guard (Python, Go, TypeScript)
got=$(printf '{"toolCall":{"name":"read_file","args":{"Path":"web/node_modules/pkg/index.js"}}}' | hooks/guard-noise-reads.sh | decision)
expect "read_file in node_modules: denies" deny "$got"

got=$(printf '{"toolCall":{"name":"read_file","args":{"Path":"/repo/.venv/lib/python3.12/site-packages/a.py"}}}' | hooks/guard-noise-reads.sh | decision)
expect "read_file in .venv: denies" deny "$got"

got=$(printf '{"toolCall":{"name":"read_file","args":{"Path":"api/go.sum"}}}' | hooks/guard-noise-reads.sh | decision)
expect "read_file of go.sum: denies" deny "$got"

got=$(printf '{"toolCall":{"name":"read_file","args":{"Path":"package-lock.json"}}}' | hooks/guard-noise-reads.sh | decision)
expect "read_file of package-lock.json: denies" deny "$got"

got=$(printf '{"toolCall":{"name":"read_file","args":{"Path":"src/main.ts"}}}' | hooks/guard-noise-reads.sh | decision)
expect "read_file of src/main.ts: allows" allow "$got"

got=$(printf '{"toolCall":{"name":"read_file","args":{"Path":"api/go.mod"}}}' | hooks/guard-noise-reads.sh | decision)
expect "read_file of go.mod: allows" allow "$got"

got=$(printf '{"toolCall":{"name":"read_file","args":{"Path":"pyproject.toml"}}}' | hooks/guard-noise-reads.sh | decision)
expect "read_file of pyproject.toml: allows" allow "$got"

# PreToolUse swarm model switch guard
got=$(printf '{"toolCall":{"name":"swarm","args":{"action":"model","name":"worker-1","model":"flash"}}}' | hooks/guard-swarm-model.sh | decision)
expect "swarm action=model: denies" deny "$got"

got=$(printf '{"toolCall":{"name":"swarm","args":{"action":"status"}}}' | hooks/guard-swarm-model.sh | decision)
expect "swarm action=status: allows" allow "$got"

# PreInvocation model lock hook
got=$(printf '{"conversationId":"conv-1","modelName":"Gemini 4 Hydrogen (High)"}' | hooks/guard-model-lock.sh | termination)
expect "model lock initial turn: allows and records" allow "$got"

got=$(printf '{"conversationId":"conv-1","modelName":"Gemini 4 Hydrogen (High)"}' | hooks/guard-model-lock.sh | termination)
expect "model lock same model: allows" allow "$got"

got=$(printf '{"conversationId":"conv-1","modelName":"Gemini 4 Hydrogen (Medium)"}' | hooks/guard-model-lock.sh | termination)
expect "model lock changed thinking effort: terminates" terminate "$got"

got=$(printf '{"conversationId":"conv-1","modelName":"Gemini 4 Flash (High)"}' | hooks/guard-model-lock.sh | termination)
expect "model lock changed model: terminates" terminate "$got"

got=$(printf '{"conversationId":"conv-1","modelName":"Gemini 4 Hydrogen (High)"}' | hooks/guard-model-lock.sh | termination)
expect "model lock reverted to original model: allows" allow "$got"

got=$(printf '{"conversationId":"conv-2","modelName":"Gemini 4 Flash (Low)"}' | hooks/guard-model-lock.sh | termination)
expect "model lock separate conversationId: allows" allow "$got"

got=$(printf '{"conversationId":"conv-3","modelName":"gemini-pro-orchestrator-neon"}' | hooks/guard-model-lock.sh | termination)
expect "model lock orchestrator initial turn: allows and records" allow "$got"

got=$(printf '{"conversationId":"conv-3","modelName":"gemini-flash-worker-agy"}' | hooks/guard-model-lock.sh | termination)
expect "model lock orchestrator to worker handoff: allows" allow "$got"

got=$(printf '{"conversationId":"conv-3","modelName":"gemini-pro-orchestrator-neon"}' | hooks/guard-model-lock.sh | termination)
expect "model lock orchestrator resumed: allows" allow "$got"

got=$(printf '{"conversationId":"conv-3","modelName":"Gemini 4 Flash (Low)"}' | hooks/guard-model-lock.sh | termination)
expect "model lock orchestrator to unrelated model: terminates" terminate "$got"

got=$(printf '{"conversationId":"conv-4","modelName":"Gemini 4 Flash (Low)"}' | hooks/guard-model-lock.sh | termination)
got=$(printf '{"conversationId":"conv-4","modelName":"gemini-flash-worker-agy"}' | hooks/guard-model-lock.sh | termination)
expect "model lock non-orchestrator to worker model: terminates" terminate "$got"

# PreInvocation cache watch hook
cp settings/cache-watch.json "$ANTIGRAVITY_CONFIG_DIR/cache-watch.json"
mkdir -p "$ANTIGRAVITY_CONFIG_DIR/state/cache-watch"
now=$(date +%s)

got=$(printf '{"invocationNum":0,"conversationId":"cw-1","modelName":"Gemini 4 Hydrogen (High)"}' | hooks/cache-watch.sh | termination)
expect "cache watch initial turn: allows and records" allow "$got"

echo "$((now - 120))" >"$ANTIGRAVITY_CONFIG_DIR/state/cache-watch/cw-1"
got=$(printf '{"invocationNum":0,"conversationId":"cw-1","modelName":"Gemini 4 Hydrogen (High)"}' | hooks/cache-watch.sh | termination)
expect "cache watch Gemini 4 at 120s (<5m): allows" allow "$got"

echo "$((now - 360))" >"$ANTIGRAVITY_CONFIG_DIR/state/cache-watch/cw-1"
got=$(printf '{"invocationNum":0,"conversationId":"cw-1","modelName":"Gemini 4 Hydrogen (High)"}' | hooks/cache-watch.sh | termination)
expect "cache watch Gemini 4 at 360s (>5m): terminates once" terminate "$got"

got=$(printf '{"invocationNum":0,"conversationId":"cw-1","modelName":"Gemini 4 Hydrogen (High)"}' | hooks/cache-watch.sh | termination)
expect "cache watch same episode resend: allows" allow "$got"

echo "$((now - 360))" >"$ANTIGRAVITY_CONFIG_DIR/state/cache-watch/cw-2"
got=$(printf '{"invocationNum":0,"conversationId":"cw-2","modelName":"Claude Sonnet 4.6"}' | ANTIGRAVITY_PLAN=max hooks/cache-watch.sh | termination)
expect "cache watch Claude on Max at 360s (<1h): allows" allow "$got"

echo "$((now - 360))" >"$ANTIGRAVITY_CONFIG_DIR/state/cache-watch/cw-3"
got=$(printf '{"invocationNum":0,"conversationId":"cw-3","modelName":"Claude Sonnet 4.6"}' | ANTIGRAVITY_PLAN=pro hooks/cache-watch.sh | termination)
expect "cache watch Claude on Pro at 360s (>5m): terminates once" terminate "$got"

echo "$((now - 360))" >"$ANTIGRAVITY_CONFIG_DIR/state/cache-watch/cw-4"
got=$(printf '{"invocationNum":1,"conversationId":"cw-4","modelName":"Gemini 4 Hydrogen (High)"}' | hooks/cache-watch.sh | termination)
expect "cache watch invocationNum 1: debounced" allow "$got"
refreshed=$(<"$ANTIGRAVITY_CONFIG_DIR/state/cache-watch/cw-4")
got=$([[ $refreshed -ge $now ]] && echo true || echo false)
expect "cache watch invocationNum 1: refreshes timestamp" true "$got"

echo "$((now - 360))" >"$ANTIGRAVITY_CONFIG_DIR/state/cache-watch/cw-4"
got=$(printf '{"invocationNum":0,"conversationId":"cw-4","modelName":"Gemini 4 Hydrogen (High)"}' | hooks/cache-watch.sh --reset | termination)
expect "cache watch PostInvocation reset: allows" allow "$got"
refreshed=$(<"$ANTIGRAVITY_CONFIG_DIR/state/cache-watch/cw-4")
got=$([[ $refreshed -ge $now ]] && echo true || echo false)
expect "cache watch PostInvocation reset: refreshes timestamp" true "$got"

got=$(printf '{"invocationNum":0,"conversationId":"cw-4","modelName":"Gemini 4 Hydrogen (High)"}' | hooks/cache-watch.sh | termination)
expect "cache watch after reset within TTL: allows" allow "$got"

cat >"$ANTIGRAVITY_CONFIG_DIR/cache-watch.json" <<'EOF'
{"default_plan":"max","default_ttl_seconds":300,"plans":{"pro":{"ttl_seconds":300},"max":{"ttl_seconds":3600}},"models":{"custom-long":{"ttl_seconds":1800}}}
EOF
echo "$((now - 600))" >"$ANTIGRAVITY_CONFIG_DIR/state/cache-watch/cw-5"
got=$(printf '{"invocationNum":0,"conversationId":"cw-5","modelName":"Custom Long Model"}' | hooks/cache-watch.sh | termination)
expect "cache watch custom model ttl_seconds=1800 at 600s: allows" allow "$got"
cp settings/cache-watch.json "$ANTIGRAVITY_CONFIG_DIR/cache-watch.json"

# PostInvocation context meter and PreToolUse context checkpoint
cp settings/context-checkpoint.json "$ANTIGRAVITY_CONFIG_DIR/context-checkpoint.json"
tx=$(mktemp)
printf '{"type":"PLANNER_RESPONSE","input_tokens":3000,"cache_read_tokens":160000,"output_tokens":450}\n' >"$tx"
printf '{"conversationId":"cm-1","transcriptPath":"%s"}' "$tx" | hooks/context-meter.sh
read -r got_ctx got_delta got_out _got_stamp <"$ANTIGRAVITY_CONFIG_DIR/state/context-meter/context-cm-1"
expect "context meter records total context" 163000 "$got_ctx"
expect "context meter records initial delta" 163000 "$got_delta"
expect "context meter records output tokens" 450 "$got_out"

got=$(printf '{"conversationId":"cm-1","toolCall":{"name":"run_command"}}' | hooks/context-checkpoint.sh | decision)
expect "context checkpoint at 163k (>150k): asks" ask "$got"

got=$(printf '{"conversationId":"cm-1","toolCall":{"name":"run_command"}}' | hooks/context-checkpoint.sh | decision)
expect "context checkpoint at 163k again: no second prompt" allow "$got"

printf '{"type":"PLANNER_RESPONSE","input_tokens":2500,"cache_read_tokens":210000,"output_tokens":300}\n' >>"$tx"
printf '{"conversationId":"cm-1","transcriptPath":"%s"}' "$tx" | hooks/context-meter.sh
read -r got_ctx got_delta _o _s <"$ANTIGRAVITY_CONFIG_DIR/state/context-meter/context-cm-1"
expect "context meter records growth delta" 49500 "$got_delta"

got=$(printf '{"conversationId":"cm-1","toolCall":{"name":"read_file"}}' | hooks/context-checkpoint.sh | decision)
expect "context checkpoint at 212.5k (>200k): asks again" ask "$got"
rm -f "$tx"

# PreInvocation loop concision hook
got=$(printf '{"invocationNum":0,"lastUserInput":"scheduled task: check benchmark progress"}' | hooks/loop-concision.sh | injects)
expect "scheduled task at invocationNum 0: injects concision" context "$got"

got=$(printf '{"invocationNum":1,"lastUserInput":"scheduled task: check benchmark progress"}' | hooks/loop-concision.sh | injects)
expect "scheduled task at invocationNum 1: debounced" allow "$got"

got=$(printf '{"invocationNum":0,"lastUserInput":"fix the parser bug"}' | hooks/loop-concision.sh | injects)
expect "normal prompt: no injection" allow "$got"

# Installer round-trips in throwaway ANTIGRAVITY_CONFIG_DIR
printf '{"foreign-hook":{"Stop":[{"type":"command","command":"true"}]}}\n' >"$ANTIGRAVITY_CONFIG_DIR/hooks.json"
python3 scripts/apply-hooks.py >/dev/null
got=$(python3 scripts/apply-hooks.py --check >/dev/null && jq -r 'has("foreign-hook") and has("guard-transcript-reads") and has("guard-noise-reads") and has("guard-model-lock") and has("guard-swarm-model") and has("cache-watch") and has("context-checkpoint") and has("context-meter") and has("loop-concision")' "$ANTIGRAVITY_CONFIG_DIR/hooks.json")
expect "apply-hooks preserves foreign hooks and passes --check" true "$got"

python3 scripts/apply-hooks.py --remove >/dev/null
got=$(jq -r 'has("foreign-hook") and (has("guard-transcript-reads") | not)' "$ANTIGRAVITY_CONFIG_DIR/hooks.json")
expect "apply-hooks --remove drops only repo hooks" true "$got"

printf '<!-- FOREIGN_START -->\nkeep\n<!-- FOREIGN_END -->\n' >"$ANTIGRAVITY_CONFIG_DIR/AGENTS.md"
python3 scripts/apply-block.py "$ANTIGRAVITY_CONFIG_DIR/AGENTS.md" instructions/codegraph.md CODEGRAPH >/dev/null
python3 scripts/apply-block.py "$ANTIGRAVITY_CONFIG_DIR/AGENTS.md" instructions/context-mode.md CONTEXT_MODE >/dev/null
python3 scripts/apply-block.py "$ANTIGRAVITY_CONFIG_DIR/AGENTS.md" instructions/token-discipline.md TOKEN_DISCIPLINE >/dev/null
got=$(
  python3 scripts/apply-block.py "$ANTIGRAVITY_CONFIG_DIR/AGENTS.md" instructions/codegraph.md CODEGRAPH --check &&
  python3 scripts/apply-block.py "$ANTIGRAVITY_CONFIG_DIR/AGENTS.md" instructions/context-mode.md CONTEXT_MODE --check &&
  python3 scripts/apply-block.py "$ANTIGRAVITY_CONFIG_DIR/AGENTS.md" instructions/token-discipline.md TOKEN_DISCIPLINE --check &&
  grep -q "FOREIGN_START" "$ANTIGRAVITY_CONFIG_DIR/AGENTS.md" &&
  echo true || echo false
)
expect "apply-block preserves foreign block and passes --check for all blocks" true "$got"

: >"$ANTIGRAVITY_CONFIG_DIR/mcp_config.json"
python3 scripts/apply-mcp.py "$ANTIGRAVITY_CONFIG_DIR/mcp_config.json" codegraph -- codegraph serve --mcp >/dev/null
got=$(python3 scripts/apply-mcp.py "$ANTIGRAVITY_CONFIG_DIR/mcp_config.json" codegraph --check -- codegraph serve --mcp && echo true || echo false)
expect "apply-mcp handles 0-byte file and passes --check" true "$got"

python3 scripts/apply-mcp.py "$ANTIGRAVITY_CONFIG_DIR/mcp_config.json" google-colab --url https://colaboratory.googleapis.com/mcp --auth-provider google_credentials --timeout 600 >/dev/null
got=$(
  python3 scripts/apply-mcp.py "$ANTIGRAVITY_CONFIG_DIR/mcp_config.json" google-colab --check --url https://colaboratory.googleapis.com/mcp --auth-provider google_credentials --timeout 600 &&
  python3 scripts/apply-mcp.py "$ANTIGRAVITY_CONFIG_DIR/mcp_config.json" codegraph --check -- codegraph serve --mcp &&
  echo true || echo false
)
expect "apply-mcp registers remote HTTP MCP while preserving stdio entries" true "$got"

python3 scripts/apply-mcp.py "$ANTIGRAVITY_CONFIG_DIR/mcp_config.json" google-colab --remove >/dev/null
got=$(
  ! python3 scripts/apply-mcp.py "$ANTIGRAVITY_CONFIG_DIR/mcp_config.json" google-colab --check --url https://colaboratory.googleapis.com/mcp --auth-provider google_credentials --timeout 600 &&
  python3 scripts/apply-mcp.py "$ANTIGRAVITY_CONFIG_DIR/mcp_config.json" codegraph --check -- codegraph serve --mcp &&
  echo true || echo false
)
expect "apply-mcp --remove drops only the named MCP entry" true "$got"

printf '\n%d passed, %d failed\n' "$pass" "$fail"
exit $(( fail > 0 ))
