#!/bin/bash

set -euo pipefail

repo_root() {
  git rev-parse --show-toplevel
}

require_command() {
  if ! command -v "$1" >/dev/null 2>&1; then
    printf 'Missing required command: %s\n' "$1" >&2
    return 1
  fi
}

config_value() {
  local key="$1"
  sed -n "s/^$key=//p" "$(repo_root)/app.conf"
}

configure_swift_caches() {
  local root
  root="$(repo_root)"
  export CLANG_MODULE_CACHE_PATH="$root/.build/module-cache"
  export SWIFTPM_MODULECACHE_OVERRIDE="$root/.build/module-cache"
  mkdir -p "$CLANG_MODULE_CACHE_PATH"
}
