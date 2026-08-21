#!/bin/bash

set -euo pipefail

if [[ $# -ne 2 ]]; then
  printf 'Usage: %s "App Name" com.example.bundle-id\n' "$0" >&2
  exit 2
fi

DISPLAY_NAME="$1"
BUNDLE_ID="$2"
APP_NAME="$(printf '%s' "$DISPLAY_NAME" | tr -cd '[:alnum:]')"
ROOT="$(git rev-parse --show-toplevel)"
APP_DIR="$ROOT/Apps/$APP_NAME"

if [[ ! "$DISPLAY_NAME" =~ ^[A-Za-z][A-Za-z0-9[:space:]-]*$ ]]; then
  printf 'App name may contain letters, numbers, spaces, and hyphens.\n' >&2
  exit 2
fi

if [[ -z "$APP_NAME" || ! "$APP_NAME" =~ ^[A-Za-z][A-Za-z0-9]*$ ]]; then
  printf 'App name must contain letters and may contain numbers.\n' >&2
  exit 2
fi

if [[ ! "$BUNDLE_ID" =~ ^[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+$ ]]; then
  printf 'Invalid bundle identifier: %s\n' "$BUNDLE_ID" >&2
  exit 2
fi

if [[ -e "$APP_DIR" ]]; then
  printf 'App already exists: %s\n' "$APP_DIR" >&2
  exit 1
fi

mkdir -p "$APP_DIR/Sources/$APP_NAME" "$APP_DIR/Tests/${APP_NAME}Tests"

cat > "$APP_DIR/Package.swift" <<EOF
// swift-tools-version: 6.2

import PackageDescription

let package = Package(
    name: "$APP_NAME",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "$APP_NAME", targets: ["$APP_NAME"])
    ],
    targets: [
        .executableTarget(
            name: "$APP_NAME",
            swiftSettings: [
                .defaultIsolation(MainActor.self),
                .enableUpcomingFeature("StrictConcurrency")
            ]
        ),
        .testTarget(
            name: "${APP_NAME}Tests",
            dependencies: ["$APP_NAME"]
        )
    ]
)
EOF

cat > "$APP_DIR/Sources/$APP_NAME/${APP_NAME}App.swift" <<EOF
import SwiftUI

@main
struct ${APP_NAME}App: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .windowResizability(.contentSize)
    }
}

struct ContentView: View {
    var body: some View {
        ContentUnavailableView(
            "$DISPLAY_NAME",
            systemImage: "hammer",
            description: Text("Replace this placeholder with one tiny tool.")
        )
        .frame(width: 520, height: 320)
    }
}

#Preview {
    ContentView()
}
EOF

cat > "$APP_DIR/Tests/${APP_NAME}Tests/${APP_NAME}Tests.swift" <<EOF
import Testing
@testable import $APP_NAME

@Test func appTargetLoads() {
    #expect(Bool(true))
}
EOF

cat > "$APP_DIR/README.md" <<EOF
# $DISPLAY_NAME

One-sentence purpose goes here.

## Development

\`scripts/verify.sh $APP_NAME\`

Bundle identifier: \`$BUNDLE_ID\`
EOF

{
  printf 'APP_NAME=%s\n' "$APP_NAME"
  printf 'DISPLAY_NAME=%s\n' "$DISPLAY_NAME"
  printf 'BUNDLE_ID=%s\n' "$BUNDLE_ID"
  printf 'MINIMUM_SYSTEM_VERSION=%s\n' '14.0'
} > "$APP_DIR/app.conf"

printf 'Created %s\n' "$APP_DIR"
printf 'Next: scripts/verify.sh %s\n' "$APP_NAME"
