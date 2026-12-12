#!/usr/bin/env python3
"""Manage one stdio MCP server entry inside Antigravity's mcp_config.json.

    apply-mcp.py TARGET NAME -- COMMAND [ARGS...]   write or update mcpServers.NAME
    apply-mcp.py TARGET NAME --check                exit 1 if missing or different
    apply-mcp.py TARGET NAME --remove               delete mcpServers.NAME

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


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("target", help="path to mcp_config.json")
    parser.add_argument("name", help="MCP server key under mcpServers")
    group = parser.add_mutually_exclusive_group()
    group.add_argument("--check", action="store_true", help="exit 1 if missing or stale")
    group.add_argument("--remove", action="store_true", help="remove the server entry")
    parser.add_argument("cmd", nargs="*", help="command and args (after --)")
    args = parser.parse_args()

    target = Path(args.target).expanduser()
    data = load_json(target)
    servers = data.get(MCP_SERVERS_KEY) if isinstance(data.get(MCP_SERVERS_KEY), dict) else {}

    if not args.remove and not args.cmd:
        parser.error("COMMAND is required unless --remove is specified")

    expected = {COMMAND_KEY: args.cmd[0], ARGS_KEY: args.cmd[1:]} if args.cmd else None

    if args.check:
        current = servers.get(args.name)
        if (
            isinstance(current, dict)
            and current.get(COMMAND_KEY) == expected[COMMAND_KEY]
            and current.get(ARGS_KEY, []) == expected[ARGS_KEY]
        ):
            return EXIT_OK
        return EXIT_DIFF

    updated = dict(data)
    new_servers = dict(servers)
    if args.remove:
        new_servers.pop(args.name, None)
    else:
        entry = dict(new_servers.get(args.name, {})) if isinstance(new_servers.get(args.name), dict) else {}
        entry[COMMAND_KEY] = expected[COMMAND_KEY]
        entry[ARGS_KEY] = expected[ARGS_KEY]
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
