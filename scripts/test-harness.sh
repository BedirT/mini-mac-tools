#!/bin/bash

set -euo pipefail

ROOT="$(git rev-parse --show-toplevel)"
TMP="$(mktemp -d "${TMPDIR:-/tmp}/mini-mac-tools.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT

mkdir -p "$TMP/scripts"
cp \
  "$ROOT/scripts/lib.sh" \
  "$ROOT/scripts/new-app.sh" \
  "$ROOT/scripts/package.sh" \
  "$TMP/scripts/"
git -C "$TMP" init -q
export CLANG_MODULE_CACHE_PATH="$TMP/.build/module-cache"
export SWIFTPM_MODULECACHE_OVERRIDE="$TMP/.build/module-cache"
mkdir -p "$CLANG_MODULE_CACHE_PATH"

(cd "$TMP" && scripts/new-app.sh "Harness Smoke" com.example.harness-smoke >/dev/null)

test -f "$TMP/Apps/HarnessSmoke/Package.swift"
test -f "$TMP/Apps/HarnessSmoke/app.conf"
swift package --disable-sandbox --package-path "$TMP/Apps/HarnessSmoke" dump-package >/dev/null
swift test --disable-sandbox --package-path "$TMP/Apps/HarnessSmoke" >/dev/null
(cd "$TMP" && VERSION=0.0.1 scripts/package.sh HarnessSmoke >/dev/null)

test -f "$TMP/dist/HarnessSmoke/HarnessSmoke-0.0.1.zip"
test -f "$TMP/dist/HarnessSmoke/HarnessSmoke-0.0.1.zip.sha256"
(cd "$TMP/dist/HarnessSmoke" && shasum -a 256 -c HarnessSmoke-0.0.1.zip.sha256 >/dev/null)
codesign --verify --deep --strict "$TMP/dist/HarnessSmoke/Harness Smoke.app"

if (cd "$TMP" && scripts/new-app.sh "Harness Smoke" com.example.harness-smoke >/dev/null 2>&1); then
  printf 'new-app unexpectedly overwrote an existing app\n' >&2
  exit 1
fi

printf 'test-harness: OK\n'
