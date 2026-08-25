#!/bin/bash

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=lib.sh
source "$SCRIPT_DIR/lib.sh"

ROOT="$(repo_root)"
configure_swift_caches
APP="$(config_value APP_NAME)"
swift build --disable-sandbox --package-path "$ROOT" --product "$APP"

printf 'build: OK\n'
