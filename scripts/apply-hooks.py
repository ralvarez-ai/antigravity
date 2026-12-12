#!/usr/bin/env python3
"""Merge this repository's Antigravity hooks into ~/.gemini/config/hooks.json.

Each top-level key in settings/antigravity-hooks.json is a named hook object.
This script replaces only the hook keys defined by the repository and leaves
foreign keys untouched. Every write is preceded by a timestamped backup.

Usage:
    apply-hooks.py --dry-run   show the merged result, write nothing
    apply-hooks.py --check     exit 1 if any repository hook is missing or stale
    apply-hooks.py --remove    remove this repository's hook keys
    apply-hooks.py --restore   restore the most recent backup
    apply-hooks.py             apply the merge
"""

from __future__ import annotations

import argparse
import json
import os
import shutil
import sys
import time
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
SOURCE = REPO / "settings" / "antigravity-hooks.json"


def config_dir() -> Path:
    env = os.environ.get("ANTIGRAVITY_CONFIG_DIR", "").strip()
    return Path(env).expanduser() if env else Path.home() / ".gemini" / "config"


def load_ours(cfg: Path) -> dict:
    text = SOURCE.read_text(encoding="utf-8").replace("__CONFIG_DIR__", str(cfg))
    return json.loads(text)


def load_live(path: Path) -> dict:
    if not path.exists():
        return {}
    raw = path.read_text(encoding="utf-8").strip()
    return json.loads(raw) if raw else {}


def backup_file(path: Path) -> None:
    if path.exists():
        stamp = time.strftime("%Y%m%d-%H%M%S")
        shutil.copy2(path, path.with_name(f"{path.name}.bak.{stamp}"))


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    group = parser.add_mutually_exclusive_group()
    group.add_argument("--dry-run", action="store_true", help="print merged JSON, write nothing")
    group.add_argument("--check", action="store_true", help="exit 1 if hooks are missing or stale")
    group.add_argument("--remove", action="store_true", help="remove repository hooks")
    group.add_argument("--restore", action="store_true", help="restore the most recent backup")
    args = parser.parse_args()

    cfg = config_dir()
    target = cfg / "hooks.json"

    if args.restore:
        backups = sorted(cfg.glob("hooks.json.bak.*"))
        if not backups:
            print("no backup to restore", file=sys.stderr)
            return 1
        shutil.copy2(backups[-1], target)
        print(f"  ✓ restored {backups[-1]} -> {target}")
        return 0

    ours = load_ours(cfg)
    live = load_live(target)

    if args.check:
        missing = [key for key, val in ours.items() if live.get(key) != val]
        if missing:
            print(f"{target}: missing or stale hooks: {', '.join(missing)}")
            return 1
        print(f"{target}: all repository hooks present")
        return 0

    updated = dict(live)
    if args.remove:
        for key in ours:
            updated.pop(key, None)
    else:
        for key, val in ours.items():
            updated[key] = val

    rendered = json.dumps(updated, indent=2, ensure_ascii=False) + "\n"
    if args.dry_run:
        print(rendered, end="")
        return 0

    current_raw = target.read_text(encoding="utf-8") if target.exists() else ""
    if current_raw == rendered:
        print(f"  = hooks unchanged in {target}")
        return 0

    backup_file(target)
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_text(rendered, encoding="utf-8")
    action = "removed from" if args.remove else "written to"
    print(f"  ✓ hooks {action} {target}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
