#!/bin/bash

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=lib.sh
source "$SCRIPT_DIR/lib.sh"

require_command git
require_command swift
require_command xcodebuild
require_command codesign
require_command ditto

printf 'Repository: %s\n' "$(repo_root)"
printf 'macOS:      %s\n' "$(sw_vers -productVersion)"
printf 'Xcode:      %s\n' "$(xcodebuild -version | paste -sd ' ' -)"
printf 'Swift:      %s\n' "$(swift --version 2>&1 | sed -n '1p')"
printf 'App:        %s\n' "$(config_value DISPLAY_NAME)"
printf 'doctor: OK\n'
