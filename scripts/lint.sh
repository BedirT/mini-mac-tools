#!/bin/bash

set -euo pipefail

ROOT="$(git rev-parse --show-toplevel)"

swift format lint --recursive --parallel --strict "$ROOT/Sources" "$ROOT/Tests"

for script in "$ROOT"/scripts/*.sh; do
  bash -n "$script"
done

printf 'lint: OK\n'
