---
title: Lock session model and watch cache expiry by plan and model
priority: p1
section: guardrails
topics:
    - cache
    - models
    - hooks
---
Added mid-session model/thinking-effort lock (`hooks/guard-model-lock.sh` on
`PreInvocation`, `hooks/guard-swarm-model.sh` on `PreToolUse` `swarm`) and
plan/model idle-expiry watcher (`hooks/cache-watch.sh` + `settings/cache-watch.json`,
5m Gemini and 5m Pro / 1h Max Claude), plus `instructions/token-discipline.md`
guidance and shared helpers in `hooks/lib.sh`.

Evidence: `task test` passes all model-lock, swarm-model, and cache-watch smoke
tests; released as `v0.2.1` and installed to `~/.gemini/config`.
