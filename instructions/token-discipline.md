## Token discipline

- End every subagent brief with: "Report in caveman style: fragments, no filler; keep paths, symbols and code exact; `file:line` refs; stay under N words." Pick N for the task.
- Handoff and scratch notes written only for another model follow the same style. Commits, docs, code and replies to the user do not.
- Never change the active model or thinking effort mid-session (e.g., via `swarm` `action: "model"` or advising `/model` mid-thread) — switching breaks the prompt prefix cache and forces a full cold re-read. Start a new session (`/clear`) or delegate to a subagent (`invoke_subagent`) instead.
