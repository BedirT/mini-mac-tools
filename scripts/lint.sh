#!/bin/bash

set -euo pipefail

ROOT="$(git rev-parse --show-toplevel)"

if [[ -d "$ROOT/Apps" ]] && find "$ROOT/Apps" -name '*.swift' -print -quit | grep -q .; then
  swift format lint --recursive --parallel --strict "$ROOT/Apps"
else
  printf 'lint: no Swift files yet\n'
fi

for script in "$ROOT"/scripts/*.sh; do
  bash -n "$script"
done

printf 'lint: OK\n'

