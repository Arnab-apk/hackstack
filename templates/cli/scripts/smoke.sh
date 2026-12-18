#!/usr/bin/env bash
# Smoke check: run the CLI help and one happy-path command.
set -euo pipefail
cd "$(dirname "$0")/.."
./run.sh --help >/dev/null
./run.sh hack --json | grep -q 'Hello, hack'
echo "smoke ok: cli"
