#!/bin/bash

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=lib.sh
source "$SCRIPT_DIR/lib.sh"

ROOT="$(repo_root)"
configure_swift_caches
swift test --disable-sandbox --package-path "$ROOT"

printf 'test: OK\n'
