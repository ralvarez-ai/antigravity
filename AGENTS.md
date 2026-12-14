# AGENTS.md — antigravity

Applies the Antigravity setup for this machine. The product is `task install`: it
must stay idempotent, back up what it edits, and leave other tools' config alone.

## Rules

- **Idempotent.** Running `task install` twice changes nothing the second time. Tool
  steps carry a `status:` check; instruction files are edited only inside the
  `TOKEN_DISCIPLINE` markers (`scripts/apply-block.py`); hooks and MCP entries merge by
  name and preserve foreign entries.
- **Pinned.** `CODEGRAPH_VERSION` in `Taskfile.yml` matches the sibling `claude`
  and `opencode` repos; `RTK_VERSION` and shared `~/.config/rtk/` live in `../rtk`.
- **Foreign blocks stay.** CodeGraph and other tools keep their own marked blocks in
  `~/.gemini/config/AGENTS.md`; never rewrite outside our markers.
- **No secrets.** No API keys, OAuth tokens, or credentials files.
- **Nothing is committed or pushed** unless the owner asks.

## Checks

```bash
task lint     # bash -n on hooks, py_compile on scripts, jq on JSON
task test     # hook and installer smoke tests in a throwaway config dir
task check    # read-only state report
task docs     # docs_lint.py over docs/
```

Every change to what `task install` writes needs a `CHANGELOG.md` entry.
