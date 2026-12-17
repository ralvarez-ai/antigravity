# Changelog

All notable changes to this repository. Format based on
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/); versioning follows
[Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added

- `instructions/codegraph.md` (`CODEGRAPH` block) and `instructions/context-mode.md`
  (`CONTEXT_MODE` block) applied into `~/.gemini/config/AGENTS.md` by
  `task install:instructions`, checked in `task check`, removed by `task uninstall`,
  and tested in `scripts/selftest.sh`.
- `task install:colab`: installs the `google-colab` Antigravity plugin
  (`colab-operator` + `colab-mcp`) and registers the hosted `google-colab`
  Remote MCP (`https://colaboratory.googleapis.com/mcp`) via `scripts/apply-mcp.py`
  (`--url`, `--auth-provider`, `--timeout`), covered in `task check` and `scripts/selftest.sh`.

### Fixed

- Allow the `guard-model-lock.sh` orchestrator-to-worker model handoff
  (`gemini-pro-orchestrator-neon` -> `gemini-flash-worker-agy`) under the same
  `conversationId` instead of terminating the session; other mid-session model
  and thinking-effort switches remain blocked.
- Refresh the `cache-watch.sh` timestamp on every agent response via
  `PostInvocation --reset` and on `invocationNum > 0` PreInvocation calls, so
  long-running tasks no longer trigger a stale cache-expiry block at the next
  prompt.
- Pass `--agent gemini` to `context-mode server` in
  `~/.gemini/config/mcp_config.json` (`task install:context-mode` /
  `task check`) so `context-mode` `2.2.20` resolves the workspace without
  throwing `Project source --agent is missing` under `agy`.

### Changed

- Delegated `install:rtk` binary and `~/.config/rtk/` setup to the sibling
  `../rtk` repository (`v1.3.0`, `rtk:posthook`, trusted `filters.toml`), keeping
  only Antigravity plugin registration here.
- Bumped `CODEGRAPH_VERSION` to `1.6.7` (with `claude` and `opencode`) and pinned
  `CONTEXT_MODE_VERSION` to `2.2.20` in `Taskfile.yml`.

## [0.3.0] - 2026-12-13

### Added

- `settings/context-checkpoint.json`, `hooks/context-meter.sh` (`PostInvocation`),
  and `hooks/context-checkpoint.sh` (`PreToolUse` returning `decision: "ask"`
  once per `150k`, `200k`, `400k`, `600k` threshold); registered in
  `settings/antigravity-hooks.json`, installed by `task install:context-checkpoint`
  and `task install:hooks`, and covered in `scripts/selftest.sh`.
- `docs/backlog/` items tracking completed model-lock, cache-watch, and
  context-checkpoint guardrails plus the post-2027-01-12 Gemini 4 TTL check.

## [0.2.1] - 2026-12-13

### Changed

- Extracted shared hook constants and JSON/path helpers into `hooks/lib.sh` and
  made `settings/cache-watch.json` fully data-driven (`uses_plan` / `ttl_seconds`
  per model and plan).

## [0.2.0] - 2026-12-13

### Added

- `settings/cache-watch.json` and `hooks/cache-watch.sh` (`PreInvocation`,
  debounced on `invocationNum == 0`) with plan/model cache TTL constants (5m
  for Gemini, 5m Pro / 1h Max for Claude, overridable via `ANTIGRAVITY_PLAN` or
  `CACHE_TTL_SECONDS`) that block once per expired idle episode; installed by
  `task install:cache-watch` and `task install:hooks`, tested in
  `scripts/selftest.sh`.

## [0.1.0] - 2026-12-13

### Added

- Mid-session model-lock rule in `instructions/token-discipline.md`,
  `hooks/guard-model-lock.sh` (`PreInvocation` locking each `conversationId`
  to its initial `modelName`), and `hooks/guard-swarm-model.sh` (`PreToolUse`
  on `swarm` denying `action="model"`); registered in
  `settings/antigravity-hooks.json`, installed by `task install:hooks`, and
  covered in `scripts/selftest.sh`.
- `task install` for Google Antigravity: the `TOKEN_DISCIPLINE` block in
  `~/.gemini/config/AGENTS.md`, `guard-transcript-reads.sh` (`PreToolUse`) and
  `loop-concision.sh` (`PreInvocation`) merged into `~/.gemini/config/hooks.json`,
  the `benchmark-runner` subagent in `~/.gemini/config/agents/benchmark-runner.md`,
  the `benchmark-monitor` skill in `~/.gemini/config/skills/benchmark-monitor/`,
  RTK `v1.1.0` (`rtk init -g --agent antigravity --hook-only --auto-patch`),
  CodeGraph `1.6.3` registered in both `~/.gemini/config/mcp_config.json` and
  `~/.gemini/antigravity/mcp_config.json`, and `context-mode` registered as a
  stdio MCP server in `~/.gemini/config/mcp_config.json`.
- `hooks/guard-noise-reads.sh` (`PreToolUse` on `read_file`) to block full-file
  reads of Python, Go, and TypeScript noise (dependencies, caches, build outputs,
  and lockfiles); registered in `settings/antigravity-hooks.json`, installed by
  `task install:hooks`, and covered in `scripts/selftest.sh`.
- `scripts/apply-block.py`, `scripts/apply-hooks.py`, and `scripts/apply-mcp.py`
  for idempotent, backup-first configuration updates with `--check` and `--remove`.
- `scripts/selftest.sh` (`task test`) smoke-testing hooks and config scripts in a
  throwaway `ANTIGRAVITY_CONFIG_DIR`.
- `scripts/rsk-rollout.py` (`task check:rsk` / `task rsk:repos`) to enable
  `antigravity` in `.rsk/rsk.mod`, sync `.agents/skills/` (and `.agents/mcp_config.json`
  where MCP is configured), and ignore `.agents/skills/` across all active
  libraries and projects.
- `docs/` tree following the `docs-architect` skill (`docs/README.md`,
  `docs/backlog/project.md`, `docs/templates/backlog-item.md`).
