# antigravity

Setup for Google Antigravity (CLI, App, and IDE) on this machine: the token
tools, hooks, custom subagent, skill, and global instructions, applied
idempotently by `task install`. Sibling counterparts are `claude` and
`opencode`; all three pin the same RTK and CodeGraph versions.

## What it applies

| Piece | Source | Destination |
|---|---|---|
| Instructions blocks | `instructions/{codegraph,context-mode,token-discipline}.md` | `~/.gemini/config/AGENTS.md` (marked blocks `CODEGRAPH`, `CONTEXT_MODE`, `TOKEN_DISCIPLINE`) |
| Hooks | `hooks/*.sh`, `settings/antigravity-hooks.json` | `~/.gemini/config/hooks/` + `~/.gemini/config/hooks.json` (merge by hook key) |
| Cache watch config | `settings/cache-watch.json` | `~/.gemini/config/cache-watch.json` |
| Context checkpoint config | `settings/context-checkpoint.json` | `~/.gemini/config/context-checkpoint.json` |
| Subagent | `agents/benchmark-runner.md` | `~/.gemini/config/agents/benchmark-runner.md` |
| Skill | `skills/benchmark-monitor/` | `~/.gemini/config/skills/benchmark-monitor/` |
| RTK | `task install:rtk` | delegates core binary + `~/.config/rtk/` to `../rtk` and installs `~/.gemini/config/plugins/rtk/` |
| CodeGraph | `task install:codegraph` | npm global + `mcpServers.codegraph` in `~/.gemini/config/mcp_config.json` & `~/.gemini/antigravity/mcp_config.json` |
| context-mode | `task install:context-mode` | npm global + `mcpServers.context-mode` in `~/.gemini/config/mcp_config.json` |
| Colab | `task install:colab` | `google-colab` Antigravity plugin (`colab-operator` + `colab-mcp`) + `mcpServers.google-colab` (`https://colaboratory.googleapis.com/mcp`) in `~/.gemini/config/mcp_config.json` |

```bash
task              # list the tasks
task check        # what is applied and what is missing (read-only)
task install      # apply everything
task index:repos  # CodeGraph-index every active repo under PROJECTS_ROOT
task rsk:repos    # enable antigravity and sync rsk skills across libraries & projects
task test         # hook and script smoke tests in a throwaway config dir
task lint         # bash -n, py_compile, jq
task docs         # frontmatter and link checks over docs/
task uninstall    # remove instructions block, hooks, agent, and skill
```

## Notes

- **RTK** installs its native Antigravity plugin (`~/.gemini/config/plugins/rtk/`)
  via `rtk init -g --agent antigravity --hook-only --auto-patch`. Savings: `rtk gain`.
- **CodeGraph** (`codegraph install -t antigravity -l global -y`) writes
  `~/.gemini/antigravity/mcp_config.json` for Antigravity IDE, while Antigravity App
  and CLI (`agy`) read `~/.gemini/config/mcp_config.json`. `task install:codegraph`
  keeps both registered. `task index:repos` indexes git repos under `PROJECTS_ROOT`.
- **context-mode** is installed via `npm i -g context-mode` and wired into
  `~/.gemini/config/mcp_config.json` as `context-mode server --agent gemini`, exposing its `ctx_*`
  sandbox/search tools without importing Gemini-format hook warnings.
- **Colab** (`task install:colab`) installs the official `google-colab`
  Antigravity plugin (`agy plugin install https://github.com/googlecolab/google-colab-cli`,
  providing the `colab-operator` skill and `colab-mcp` browser bridge) and
  registers the headless `google-colab` Remote MCP endpoint
  (`https://colaboratory.googleapis.com/mcp`, `google_credentials`, `600s`
  timeout) in `~/.gemini/config/mcp_config.json`. Remote MCP requires
  `colaboratory.googleapis.com` enabled on your GCP quota project and Google ADC
  (`gcloud auth application-default login` with the `colaboratory` scope).
- **Hooks**:
  - `guard-transcript-reads.sh` (`PreToolUse`, `read_file|run_command`): blocks
    reading or tailing `*.output` and raw JSONL conversation transcripts; bounded
    `grep` stays allowed.
  - `guard-model-lock.sh` (`PreInvocation`): locks each `conversationId` to its
    initial `modelName` (including thinking level) and terminates turns if the
    model changes mid-session, except the orchestrator-to-worker handoff
    (`gemini-pro-orchestrator-neon` -> `gemini-flash-worker-agy`).
  - `guard-swarm-model.sh` (`PreToolUse`, `swarm`): blocks `swarm`
    `action="model"` mid-session model switches.
  - `cache-watch.sh` (`PreInvocation`, checked on `invocationNum == 0`, plus
    `PostInvocation --reset`): predicts cache expiry per plan/model TTL from
    `settings/cache-watch.json` (5m for Gemini, 5m Pro / 1h Max for Claude) and
    blocks once per idle episode so you can `/clear` or resend deliberately; agent
    responses and non-first invocations refresh the timestamp so long tasks do not
    look idle.
  - `context-meter.sh` (`PostInvocation`): records token usage (`input_tokens +
    cache_read_tokens`, delta, output) from `transcriptPath`.
  - `context-checkpoint.sh` (`PreToolUse`, `run_command|read_file|write_file|edit_file|invoke_subagent`):
    asks for confirmation once per threshold (`150k`, `200k`, `400k`, `600k` in
    `settings/context-checkpoint.json`) so you can `/compact` or `/clear` cleanly.
  - `loop-concision.sh` (`PreInvocation`, debounced on `invocationNum == 0`): keeps
    replies to `<=5` lines on scheduled/automated wakeups.
- **Fleet `rsk` rollout**: `task rsk:repos` runs `scripts/rsk-rollout.py` across
  `LIBRARIES_ROOT` (`~/Dev/active/libraries`) and `PROJECTS_ROOT`
  (`~/Dev/active/projects`), adding `"antigravity"` to `.rsk/rsk.mod` (`rsk new --for
  antigravity --mcp=false --guide=false`), syncing `.agents/skills/` and
  `.agents/mcp_config.json` (`rsk sync -y`), and ignoring `.agents/skills/` in
  `.gitignore`.

## Removing the tools

`rtk init -g --agent antigravity --uninstall`, `python3 scripts/apply-mcp.py ~/.gemini/config/mcp_config.json context-mode --remove`, and `python3 scripts/apply-mcp.py ~/.gemini/config/mcp_config.json codegraph --remove`. `task uninstall` removes the `AGENTS.md` block, hooks, subagent, and skill.
