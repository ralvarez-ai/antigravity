#!/usr/bin/env python3
"""Manage one stdio or Streamable HTTP MCP server entry in Antigravity's mcp_config.json.

    apply-mcp.py TARGET NAME -- COMMAND [ARGS...]
    apply-mcp.py TARGET NAME --url URL [--auth-provider PROVIDER] [--timeout SEC]
    apply-mcp.py TARGET NAME --check (-- COMMAND [ARGS...] | --url URL ...)
    apply-mcp.py TARGET NAME --remove

Handles missing or zero-byte mcp_config.json files cleanly, preserves all other
entries in `mcpServers` and top-level keys, and backs up before writing.
"""

from __future__ import annotations

import argparse
import json
import shutil
import sys
import time
from pathlib import Path


MCP_SERVERS_KEY = "mcpServers"
COMMAND_KEY = "command"
ARGS_KEY = "args"
SERVER_URL_KEY = "serverUrl"
AUTH_PROVIDER_KEY = "authProviderType"
TIMEOUT_KEY = "timeoutSeconds"
BACKUP_STAMP_FORMAT = "%Y%m%d-%H%M%S"
JSON_INDENT = 2
ENCODING = "utf-8"
EXIT_OK = 0
EXIT_DIFF = 1


def load_json(path: Path) -> dict:
    if not path.exists():
        return {}
    raw = path.read_text(encoding=ENCODING).strip()
    return json.loads(raw) if raw else {}


def build_expected(args: argparse.Namespace) -> dict:
    if args.url:
        entry: dict = {SERVER_URL_KEY: args.url}
        if args.auth_provider:
            entry[AUTH_PROVIDER_KEY] = args.auth_provider
        if args.timeout is not None:
            entry[TIMEOUT_KEY] = args.timeout
        return entry
    return {COMMAND_KEY: args.cmd[0], ARGS_KEY: args.cmd[1:]}


def matches(current: object, expected: dict, is_remote: bool) -> bool:
    if not isinstance(current, dict):
        return False
    if is_remote:
        return (
            current.get(SERVER_URL_KEY) == expected.get(SERVER_URL_KEY)
            and current.get(AUTH_PROVIDER_KEY) == expected.get(AUTH_PROVIDER_KEY)
            and current.get(TIMEOUT_KEY) == expected.get(TIMEOUT_KEY)
            and COMMAND_KEY not in current
        )
    return (
        current.get(COMMAND_KEY) == expected[COMMAND_KEY]
        and current.get(ARGS_KEY, []) == expected[ARGS_KEY]
        and SERVER_URL_KEY not in current
    )


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("target", help="path to mcp_config.json")
    parser.add_argument("name", help="MCP server key under mcpServers")
    group = parser.add_mutually_exclusive_group()
    group.add_argument("--check", action="store_true", help="exit 1 if missing or stale")
    group.add_argument("--remove", action="store_true", help="remove the server entry")
    parser.add_argument("--url", help="Streamable HTTP serverUrl for a remote MCP server")
    parser.add_argument("--auth-provider", help="authProviderType for remote MCP (e.g. google_credentials)")
    parser.add_argument("--timeout", type=int, help="timeoutSeconds for remote MCP")
    parser.add_argument("cmd", nargs="*", help="command and args (after --)")
    args = parser.parse_args()

    if not args.remove:
        if args.url and args.cmd:
            parser.error("pass either --url or COMMAND, not both")
        if not args.url and not args.cmd:
            parser.error("COMMAND or --url is required unless --remove is specified")

    target = Path(args.target).expanduser()
    data = load_json(target)
    servers = data.get(MCP_SERVERS_KEY) if isinstance(data.get(MCP_SERVERS_KEY), dict) else {}
    expected = None if args.remove else build_expected(args)

    if args.check:
        assert expected is not None
        return EXIT_OK if matches(servers.get(args.name), expected, bool(args.url)) else EXIT_DIFF

    updated = dict(data)
    new_servers = dict(servers)
    if args.remove:
        new_servers.pop(args.name, None)
    else:
        assert expected is not None
        entry = dict(new_servers.get(args.name, {})) if isinstance(new_servers.get(args.name), dict) else {}
        if args.url:
            for stale in (COMMAND_KEY, ARGS_KEY, AUTH_PROVIDER_KEY, TIMEOUT_KEY):
                entry.pop(stale, None)
        else:
            for stale in (SERVER_URL_KEY, AUTH_PROVIDER_KEY, TIMEOUT_KEY):
                entry.pop(stale, None)
        entry.update(expected)
        new_servers[args.name] = entry
    updated[MCP_SERVERS_KEY] = new_servers

    rendered = json.dumps(updated, indent=JSON_INDENT, ensure_ascii=False) + "\n"
    current_raw = target.read_text(encoding=ENCODING) if target.exists() else ""
    if current_raw == rendered:
        print(f"  = {args.name} MCP unchanged in {target}")
        return EXIT_OK

    if target.exists() and target.stat().st_size > 0:
        stamp = time.strftime(BACKUP_STAMP_FORMAT)
        shutil.copy2(target, target.with_name(f"{target.name}.bak.{stamp}"))
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_text(rendered, encoding=ENCODING)
    print(f"  ✓ {args.name} MCP {'removed from' if args.remove else 'written to'} {target}")
    return EXIT_OK


if __name__ == "__main__":
    sys.exit(main())
