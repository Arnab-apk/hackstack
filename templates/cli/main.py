"""{{NAME}} — CLI starter.

Run: python3 main.py --help
"""
from __future__ import annotations

import argparse
import json
import sys


def greet(name: str) -> str:
    return f"Hello, {name}!"


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(prog="{{NAME}}", description="Hackathon CLI starter")
    parser.add_argument("name", nargs="?", default="world", help="who to greet")
    parser.add_argument("--json", action="store_true", help="machine-readable output")
    return parser


def main(argv: list[str] | None = None) -> int:
    args = build_parser().parse_args(argv)
    message = greet(args.name)
    print(json.dumps({"message": message}) if args.json else message)
    return 0


if __name__ == "__main__":
    sys.exit(main())
