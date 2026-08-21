#!/bin/bash

set -euo pipefail

repo_root() {
  git rev-parse --show-toplevel
}

app_names() {
  local root
  root="$(repo_root)"

  if [[ ! -d "$root/Apps" ]]; then
    return 0
  fi

  for manifest in "$root"/Apps/*/Package.swift; do
    [[ -f "$manifest" ]] || continue
    basename "$(dirname "$manifest")"
  done
}

resolve_apps() {
  local requested="${1:-}"
  local root
  root="$(repo_root)"

  if [[ -n "$requested" ]]; then
    if [[ ! -f "$root/Apps/$requested/Package.swift" ]]; then
      printf 'Unknown app: %s\n' "$requested" >&2
      printf 'Available apps:\n' >&2
      app_names >&2
      return 1
    fi
    printf '%s\n' "$requested"
    return 0
  fi

  app_names
}

require_command() {
  if ! command -v "$1" >/dev/null 2>&1; then
    printf 'Missing required command: %s\n' "$1" >&2
    return 1
  fi
}

configure_swift_caches() {
  local root
  root="$(repo_root)"
  export CLANG_MODULE_CACHE_PATH="$root/.build/module-cache"
  export SWIFTPM_MODULECACHE_OVERRIDE="$root/.build/module-cache"
  mkdir -p "$CLANG_MODULE_CACHE_PATH"
}
