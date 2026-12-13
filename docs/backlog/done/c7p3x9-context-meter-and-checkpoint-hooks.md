---
title: Meter transcript tokens and ask before deep context continues
priority: p1
section: guardrails
topics:
    - context
    - compaction
    - hooks
---
Added `hooks/context-meter.sh` (`PostInvocation`, parsing `input_tokens +
cache_read_tokens` and `output_tokens` from `PLANNER_RESPONSE` records in
`transcriptPath`) and `hooks/context-checkpoint.sh` (`PreToolUse`, returning
`decision: "ask"` once per threshold in `settings/context-checkpoint.json`:
`150k`, `200k`, `400k`, `600k`) so sessions can `/compact` or `/clear` at clean
boundaries instead of growing unchecked.

Evidence: `task test` (`42 passed, 0 failed`) and `task install` (`context-meter.sh`,
`context-checkpoint.sh`, and `context-checkpoint.json` `ok`).
