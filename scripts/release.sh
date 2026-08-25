#!/bin/bash

set -euo pipefail

if [[ $# -ne 1 ]]; then
  printf 'Usage: %s 0.1.0\n' "$0" >&2
  exit 2
fi

VERSION="$1"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(git rev-parse --show-toplevel)"
# shellcheck source=lib.sh
source "$SCRIPT_DIR/lib.sh"
APP="$(config_value APP_NAME)"
TAG="v$VERSION"

if [[ -n "$(git -C "$ROOT" status --short)" ]]; then
  printf 'Refusing to release from a dirty worktree.\n' >&2
  exit 1
fi

command -v gh >/dev/null 2>&1 || {
  printf 'GitHub CLI (gh) is required to publish a release.\n' >&2
  exit 1
}

"$SCRIPT_DIR/verify.sh"
VERSION="$VERSION" "$SCRIPT_DIR/package.sh"

ARCHIVE="$ROOT/dist/$APP/${APP}-${VERSION}.zip"
gh release create "$TAG" \
  "$ARCHIVE" \
  "$ARCHIVE.sha256" \
  --title "$APP $VERSION" \
  --generate-notes \
  --target "$(git -C "$ROOT" rev-parse HEAD)"

printf 'release: %s\n' "$TAG"
