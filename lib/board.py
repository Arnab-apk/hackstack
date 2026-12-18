#!/usr/bin/env python3
"""Tiny, concurrency-safe task board editor for docs/TASKS.md.

Usage:
  board.py <file> add <title> [--owner ROLE] [--now]
  board.py <file> claim <id> <role>
  board.py <file> done <id>
  board.py <file> list
  board.py <file> count
  board.py <file> lint
"""
from __future__ import annotations

import fcntl
import os
import re
import sys
import tempfile
from contextlib import contextmanager
from pathlib import Path

SECTIONS = ("Now", "Next", "Done")
# Tolerant of hand edits: "·", "-", "—" or ":" between id and title.
TASK_RE = re.compile(
    r"^- \[(?P<mark>[ x~])\] (?P<id>T\d+)\s*(?:[·\-—:]\s*|\s+)(?P<title>.*?)"
    r"(?:\s+\(@(?P<owner>[a-z0-9_-]+)\))?\s*$"
)
LOOSE_RE = re.compile(r"^- \[[^\]]*\]\s*T\d+")


def fail(msg: str) -> None:
    print(f"board: {msg}", file=sys.stderr)
    raise SystemExit(1)


@contextmanager
def lock(path: Path):
    lock_path = path.with_name(path.name + ".lock")
    lock_path.parent.mkdir(parents=True, exist_ok=True)
    fh = open(lock_path, "w")
    try:
        fcntl.flock(fh, fcntl.LOCK_EX)
        yield
    finally:
        try:
            fcntl.flock(fh, fcntl.LOCK_UN)
        finally:
            fh.close()


def read(path: Path) -> list[str]:
    if not path.exists():
        fail(f"missing {path}")
    return path.read_text().splitlines()


def write(path: Path, lines: list[str]) -> None:
    text = "\n".join(lines).rstrip() + "\n"
    fd, tmp = tempfile.mkstemp(prefix=path.name + ".", dir=str(path.parent))
    try:
        with os.fdopen(fd, "w") as fh:
            fh.write(text)
        os.replace(tmp, path)
    finally:
        if os.path.exists(tmp):
            os.unlink(tmp)


def section_bounds(lines: list[str], name: str) -> tuple[int, int]:
    """Return [start, end) line indexes of a section body."""
    start = None
    for i, line in enumerate(lines):
        if line.strip().lower() == f"## {name}".lower():
            start = i + 1
            break
    if start is None:
        fail(f"section '## {name}' not found")
    end = len(lines)
    for j in range(start, len(lines)):
        if lines[j].startswith("## "):
            end = j
            break
    return start, end


def next_id(lines: list[str]) -> str:
    ids = [int(m.group(1)) for line in lines for m in [re.search(r"\bT(\d+)\b", line)] if m]
    return f"T{max(ids, default=0) + 1}"


def find_task(lines: list[str], task_id: str) -> tuple[int, re.Match[str]]:
    task_id = task_id.upper()
    for i, line in enumerate(lines):
        m = TASK_RE.match(line)
        if m and m.group("id") == task_id:
            return i, m
    fail(f"no task {task_id}")


def insert_line(lines: list[str], start: int, end: int, line: str) -> None:
    insert_at = end
    while insert_at > start and not lines[insert_at - 1].strip():
        insert_at -= 1
    lines.insert(insert_at, line)


def cmd_add(path: Path, args: list[str]) -> None:
    owner = None
    section = "Next"
    if "--owner" in args:
        idx = args.index("--owner")
        try:
            owner = args[idx + 1]
        except IndexError:
            fail("--owner needs a value")
        del args[idx : idx + 2]
    if "--now" in args:
        args.remove("--now")
        section = "Now"
    title = " ".join(args).strip()
    if not title:
        fail("task title is required")
    with lock(path):
        lines = read(path)
        start, end = section_bounds(lines, section)
        task_id = next_id(lines)
        owner_txt = f" (@{owner})" if owner else ""
        insert_line(lines, start, end, f"- [ ] {task_id} · {title}{owner_txt}")
        write(path, lines)
    print(f"added {task_id}: {title}")


def cmd_claim(path: Path, task_id: str, role: str) -> None:
    with lock(path):
        lines = read(path)
        i, m = find_task(lines, task_id)
        title = m.group("title").strip()
        lines[i] = f"- [~] {m.group('id')} · {title} (@{role})"
        write(path, lines)
    print(f"claimed {m.group('id')} for @{role}")


def cmd_done(path: Path, task_id: str) -> None:
    with lock(path):
        lines = read(path)
        i, m = find_task(lines, task_id)
        lines.pop(i)
        start, end = section_bounds(lines, "Done")
        owner_txt = f" (@{m.group('owner')})" if m.group("owner") else ""
        insert_line(lines, start, end, f"- [x] {m.group('id')} · {m.group('title').strip()}{owner_txt}")
        write(path, lines)
    print(f"done {m.group('id')}")


def cmd_list(path: Path) -> None:
    lines = read(path)
    for line in lines:
        if TASK_RE.match(line):
            print(line[2:])


def cmd_count(path: Path) -> None:
    lines = read(path)
    counts = {"open": 0, "done": 0}
    for line in lines:
        m = TASK_RE.match(line)
        if not m:
            continue
        counts["done" if m.group("mark") == "x" else "open"] += 1
    print(f"{counts['open']} open · {counts['done']} done")


def cmd_lint(path: Path) -> None:
    lines = read(path)
    bad = 0
    for n, line in enumerate(lines, 1):
        if LOOSE_RE.match(line) and not TASK_RE.match(line):
            print(f"{path}:{n}: unparseable task line: {line}", file=sys.stderr)
            bad += 1
    if bad:
        raise SystemExit(1)
    print("board ok")


def main() -> None:
    if len(sys.argv) < 3:
        fail(__doc__ or "usage error")
    path = Path(sys.argv[1])
    cmd = sys.argv[2]
    rest = sys.argv[3:]
    if cmd == "add":
        cmd_add(path, rest)
    elif cmd == "claim":
        if len(rest) != 2:
            fail("usage: claim <id> <role>")
        cmd_claim(path, rest[0], rest[1])
    elif cmd == "done":
        if len(rest) != 1:
            fail("usage: done <id>")
        cmd_done(path, rest[0])
    elif cmd == "list":
        cmd_list(path)
    elif cmd == "count":
        cmd_count(path)
    elif cmd == "lint":
        cmd_lint(path)
    else:
        fail(f"unknown command {cmd}")


if __name__ == "__main__":
    main()
