#!/usr/bin/env bash
# PreToolUse · matcher: read_file|run_command
#
# Make the "do not read raw transcripts" guardrail executable. Files matched:
# *.output task transcripts, /tasks/*, Claude subagent/project JSONL files, and
# Antigravity conversation/transcript files.
set -uo pipefail

payload=$(cat)
tool=$(jq -r '.toolCall.name // empty' <<<"$payload" 2>/dev/null)

case $tool in
  read_file) target=$(jq -r '.toolCall.args.Path // empty' <<<"$payload" 2>/dev/null) ;;
  run_command) target=$(jq -r '.toolCall.args.CommandLine // empty' <<<"$payload" 2>/dev/null) ;;
  *) exit 0 ;;
esac

[[ -n $target ]] || exit 0

transcript_re='\.output([^[:alnum:]]|$)|/tasks/[^/[:space:]]+$|/subagents/agent-[^/]*\.jsonl|/projects/[^/]+/[0-9a-f-]+\.jsonl|\.gemini/antigravity[^/]*/conversations/[^/]+|transcript(_full)?\.jsonl'
[[ $target =~ $transcript_re ]] || exit 0

# For run_command, only block pipeline segments that read the transcript with a dump command.
if [[ $tool == run_command ]]; then
  dump_re='(^|[[:space:](])(cat|tail|head|less|more|bat|view|awk|sed)[[:space:]]'
  blocked=false
  while IFS= read -r seg; do
    if [[ $seg =~ $dump_re && $seg =~ $transcript_re ]]; then
      blocked=true
      break
    fi
  done < <(printf '%s\n' "$target" | tr '|;&' '\n')
  [[ $blocked == true ]] || exit 0
fi

jq -n '{
  decision: "deny",
  reason: "Full transcript of a task, session, or subagent: reading or tailing it dumps the whole history into the context. Use the agent'\''s final report, a bounded grep with | head -20, or the job'\''s status file."
}'
exit 0
