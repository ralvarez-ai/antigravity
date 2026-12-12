#!/usr/bin/env bash
# PreToolUse · matcher: read_file
#
# Block full-file reads of generated, vendored, cached, build-output, and
# lockfile noise for Python, Go, and TypeScript workspaces.
set -uo pipefail

payload=$(cat)
tool=$(jq -r '.toolCall.name // empty' <<<"$payload" 2>/dev/null)
[[ $tool == read_file ]] || exit 0

target=$(jq -r '.toolCall.args.Path // empty' <<<"$payload" 2>/dev/null)
[[ -n $target ]] || exit 0

# Normalize backslashes just in case.
target=${target//\\//}

# Match noisy directories and files across Python, Go, and TypeScript.
noise_re='(^|/)(node_modules|\.venv|venv|__pycache__|\.pytest_cache|\.mypy_cache|\.ruff_cache|htmlcov|vendor|dist|build|\.next|\.nuxt|\.turbo|\.vite|coverage)(/|$)|\.egg-info(/|$)|(^|/)(uv\.lock|poetry\.lock|go\.sum|package-lock\.json|pnpm-lock\.yaml|yarn\.lock|bun\.lockb?)($)|\.pyc$'

[[ $target =~ $noise_re ]] || exit 0

jq -n --arg path "$target" '{
  decision: "deny",
  reason: ("Blocked read_file on noisy/generated path (" + $path + "). Python/Go/TS dependencies, caches, build outputs, and lockfiles burn quota quickly; use a targeted grep/search or read the source/manifest file instead.")
}'
exit 0
