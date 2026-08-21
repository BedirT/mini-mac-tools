#!/bin/bash

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

"$SCRIPT_DIR/doctor.sh"
"$SCRIPT_DIR/lint.sh"
"$SCRIPT_DIR/test.sh" "${1:-}"
"$SCRIPT_DIR/build.sh" "${1:-}"

printf 'verify: OK\n'

