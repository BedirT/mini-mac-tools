#!/bin/bash

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=lib.sh
source "$SCRIPT_DIR/lib.sh"

ROOT="$(repo_root)"
configure_swift_caches
APPS="$(resolve_apps "${1:-}")"

if [[ -z "$APPS" ]]; then
  printf 'build: no apps yet\n'
  exit 0
fi

while IFS= read -r app; do
  printf '\n==> Building %s\n' "$app"
  swift build --disable-sandbox --package-path "$ROOT/Apps/$app" --product "$app"
done <<< "$APPS"

printf '\nbuild: OK\n'
