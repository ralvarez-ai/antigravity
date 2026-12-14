---
title: Register Google Colab CLI plugin and Colab MCP servers idempotently
priority: p2
section: tooling
topics:
    - colab
    - mcp
    - plugins
---
Wire the Google Colab tooling into `ralvarez-ai/antigravity` without overwriting foreign entries:
- Install/verify the `google-colab-cli` Antigravity plugin (`agy plugin install https://github.com/googlecolab/google-colab-cli`, providing `colab-operator` skill + `colab-mcp`).
- Optionally register Google's hosted Remote MCP (`https://colaboratory.googleapis.com/mcp`) and/or local `colab-mcp` (`uvx git+https://github.com/googlecolab/colab-mcp`) in `scripts/apply-mcp.py` with `task check` / `task verify` coverage.

Done when: `task install`, `task check`, and `task verify` idempotently manage and report the Colab MCP/plugin setup.
