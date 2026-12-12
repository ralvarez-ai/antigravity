#!/usr/bin/env python3
"""Enable and sync Antigravity skills with rsk across active libraries and projects.

Scans LIBRARIES_ROOT/*/* and PROJECTS_ROOT/*/* for repositories containing
`.rsk/rsk.mod`. For each matching repository:
  1. Adds "antigravity" to tools via `rsk new --for antigravity --mcp=false --guide=false`
     when not already listed in `.rsk/rsk.mod`.
  2. Runs `rsk sync -y` to link `.agents/skills/*` (and `.agents/mcp_config.json`
     when the repository already configures MCP).
  3. Ensures `.agents/skills/` is gitignored when `.git` exists and `.agents/`
     or `.agents/skills/` is not already ignored.

Usage:
    rsk-rollout.py --check      read-only fleet status (exits 1 if any repo is pending)
    rsk-rollout.py --dry-run    show which repos would be updated
    rsk-rollout.py              apply to all pending repos
"""

from __future__ import annotations

import argparse
import os
import re
import subprocess
import sys
from pathlib import Path

try:
    import tomllib
except ModuleNotFoundError:  # Python < 3.11 fallback
    tomllib = None


RSK_MOD_RELPATH = Path(".rsk") / "rsk.mod"
SKILLS_RELPATH = Path(".agents") / "skills"
GITIGNORE_KEEP_PATH = ".agents/skills/keep"
GITIGNORE_ENTRY = "\n# Skills installed by rsk (symlinks into the rsk cache; rsk.lock pins them)\n.agents/skills/\n"
TOOL_NAME = "antigravity"
LIBRARIES_ENV_VAR = "LIBRARIES_ROOT"
PROJECTS_ENV_VAR = "PROJECTS_ROOT"
DEFAULT_LIBRARIES_SUBPATH = Path("Dev") / "active" / "libraries"
DEFAULT_PROJECTS_SUBPATH = Path("Dev") / "active" / "projects"
MAX_PENDING_DISPLAY = 15
RSK_NEW_CMD = ["rsk", "new", "--for", TOOL_NAME, "--mcp=false", "--guide=false"]
RSK_SYNC_CMD = ["rsk", "sync", "-y"]
RSK_SYNC_OFFLINE_CMD = ["rsk", "--offline", "sync", "-y"]
ENCODING = "utf-8"
EXIT_OK = 0
EXIT_ERROR = 1


def parse_rsk_mod(path: Path) -> tuple[list[str], dict[str, str]]:
    """Return (tools, skills) from .rsk/rsk.mod."""
    text = path.read_text(encoding=ENCODING)
    if tomllib is not None:
        data = tomllib.loads(text)
        return list(data.get("tools", [])), dict(data.get("skills", {}))
    tools_match = re.search(r"^tools\s*=\s*\[(.*?)\]", text, re.M | re.S)
    tools = re.findall(r'"([^"]+)"', tools_match.group(1)) if tools_match else []
    skills = {}
    in_skills = False
    for line in text.splitlines():
        stripped = line.strip()
        if stripped.startswith("["):
            in_skills = stripped == "[skills]"
            continue
        if in_skills and "=" in stripped and not stripped.startswith("#"):
            key = stripped.split("=", 1)[0].strip().strip('"')
            skills[key] = "*"
    return tools, skills


def skill_name(key: str) -> str:
    """Bare skill name from either 'name' or '@owner/repo/name'."""
    return key.rsplit("/", 1)[-1]


def discover_repos(roots: list[Path]) -> list[tuple[str, Path]]:
    """Return sorted list of (label, repo_path) with .rsk/rsk.mod."""
    found: list[tuple[str, Path]] = []
    for root in roots:
        if not root.is_dir():
            continue
        for group in sorted(root.iterdir()):
            if not group.is_dir():
                continue
            for repo in sorted(group.iterdir()):
                if not repo.is_dir():
                    continue
                if (repo / RSK_MOD_RELPATH).is_file():
                    found.append((f"{root.name}/{group.name}/{repo.name}", repo))
    return found


def is_synced(repo: Path, tools: list[str], skills: dict[str, str]) -> tuple[bool, list[str]]:
    """Check whether antigravity is in tools and all declared skills are linked."""
    reasons: list[str] = []
    if TOOL_NAME not in tools:
        reasons.append(f"missing {TOOL_NAME} in tools")
    skills_dir = repo / SKILLS_RELPATH
    for raw_key in skills:
        name = skill_name(raw_key)
        if not (skills_dir / name).exists():
            reasons.append(f"missing {SKILLS_RELPATH / name}")
    return len(reasons) == 0, reasons


def ensure_gitignore(repo: Path) -> bool:
    """Add .agents/skills/ to .gitignore if .git exists and it is not ignored."""
    if not (repo / ".git").exists():
        return False
    check = subprocess.run(
        ["git", "-C", str(repo), "check-ignore", "-q", GITIGNORE_KEEP_PATH],
        capture_output=True,
        text=True,
    )
    if check.returncode == 0:
        return False
    gi = repo / ".gitignore"
    current = gi.read_text(encoding=ENCODING) if gi.exists() else ""
    if ".agents/" in current.splitlines() or ".agents/skills/" in current.splitlines():
        return False
    prefix = "" if (not current or current.endswith("\n")) else "\n"
    gi.write_text(current + prefix + GITIGNORE_ENTRY, encoding=ENCODING)
    return True


def run_cmd(cmd: list[str], cwd: Path) -> subprocess.CompletedProcess[str]:
    return subprocess.run(cmd, cwd=str(cwd), capture_output=True, text=True)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    group = parser.add_mutually_exclusive_group()
    group.add_argument("--check", action="store_true", help="read-only fleet report")
    group.add_argument("--dry-run", action="store_true", help="print pending changes without modifying repos")
    parser.add_argument("--strict", action="store_true", help="with --check, exit 1 if any repo is pending")
    parser.add_argument("--libraries-root", default=os.environ.get(LIBRARIES_ENV_VAR, str(Path.home() / DEFAULT_LIBRARIES_SUBPATH)))
    parser.add_argument("--projects-root", default=os.environ.get(PROJECTS_ENV_VAR, str(Path.home() / DEFAULT_PROJECTS_SUBPATH)))
    args = parser.parse_args()

    roots = [Path(args.libraries_root).expanduser(), Path(args.projects_root).expanduser()]
    repos = discover_repos(roots)
    if not repos:
        print("no .rsk repositories found", file=sys.stderr)
        return EXIT_ERROR

    ok_count = 0
    pending: list[tuple[str, Path, list[str]]] = []

    for label, repo in repos:
        tools, skills = parse_rsk_mod(repo / RSK_MOD_RELPATH)
        synced, reasons = is_synced(repo, tools, skills)
        if synced:
            ok_count += 1
        else:
            pending.append((label, repo, reasons))

    if args.check:
        state = "ok" if not pending else "MISS"
        print(f"  {state:<6} rsk {TOOL_NAME} {ok_count}/{len(repos)} repos synced")
        for label, _, reasons in pending[:MAX_PENDING_DISPLAY]:
            print(f"         pending: {label} ({'; '.join(reasons)})")
        if len(pending) > MAX_PENDING_DISPLAY:
            print(f"         ... and {len(pending) - MAX_PENDING_DISPLAY} more")
        return EXIT_ERROR if (args.strict and pending) else EXIT_OK

    if args.dry_run:
        print(f"would update {len(pending)}/{len(repos)} repositories ({ok_count} already synced):")
        for label, _, reasons in pending:
            print(f"  - {label}: {'; '.join(reasons)}")
        return EXIT_OK

    updated = 0
    failed = 0
    for label, repo in repos:
        tools, skills = parse_rsk_mod(repo / RSK_MOD_RELPATH)
        synced, _ = is_synced(repo, tools, skills)
        gi_needed = (repo / ".git").exists() and subprocess.run(
            ["git", "-C", str(repo), "check-ignore", "-q", GITIGNORE_KEEP_PATH],
            capture_output=True,
        ).returncode != 0
        if synced and not gi_needed:
            continue

        if TOOL_NAME not in tools:
            res = run_cmd(RSK_NEW_CMD, repo)
            if res.returncode != 0:
                print(f"  FAIL  {label}: rsk new failed: {res.stderr.strip() or res.stdout.strip()}")
                failed += 1
                continue

        res = run_cmd(RSK_SYNC_CMD, repo)
        if res.returncode != 0:
            # Retry once with --offline in case a remote source is unreachable
            res_off = run_cmd(RSK_SYNC_OFFLINE_CMD, repo)
            if res_off.returncode != 0:
                print(f"  FAIL  {label}: rsk sync failed: {res.stderr.strip() or res.stdout.strip()}")
                failed += 1
                continue

        gi_changed = ensure_gitignore(repo)
        note = " (+gitignore)" if gi_changed else ""
        print(f"  ok    {label}{note}")
        updated += 1

    print(f"\nsummary: {ok_count + updated}/{len(repos)} synced (updated={updated}, skipped={ok_count}, failed={failed})")
    return EXIT_ERROR if failed else EXIT_OK


if __name__ == "__main__":
    sys.exit(main())
