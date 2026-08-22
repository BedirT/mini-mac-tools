# Mini Mac Tools - Agent Operating Manual

This repository contains **SUPER TINY** native macOS tools built with SwiftUI.
Every app does one narrow job, runs locally, and is distributed from GitHub.

## Prime Directive

Keep it tiny. The default answer to new architecture, dependencies, services,
and abstractions is no.

A tool belongs here only when it can be described in one short sentence and has:

- one primary window or menu-bar surface;
- no accounts, backend, analytics, ads, or telemetry;
- no network access unless that single tool's job strictly requires it;
- third-party dependencies are allowed when they materially enable the tool's
  one narrow job; prefer Apple frameworks when they provide equivalent results;
- no shared framework until at least two shipped tools duplicate meaningful code.

If a requested feature turns an app into a product suite, stop and propose a
separate repository instead.

## Repository Shape

| Path | Purpose |
|---|---|
| `Apps/<AppName>/` | One independent Swift package and macOS executable. |
| `Apps/<AppName>/Sources/` | SwiftUI entry point plus the smallest useful implementation. |
| `Apps/<AppName>/Tests/` | Swift Testing coverage for non-visual behavior. |
| `scripts/` | Small shared build, test, package, and release entry points. |
| `dist/` | Generated `.app` bundles and release archives. Never commit it. |

Do not create Domain, Data, DesignSystem, Core, or Utilities modules by default.
Start in the app target. Extract only after real complexity or duplication is
visible in the code.

## Adding an App

Run:

```sh
scripts/new-app.sh "App Name" com.bedirt.app-name
scripts/verify.sh AppName
```

App directory and Swift target names use the generated PascalCase identifier.
Each app owns its version, README, tests, icon, and release history.

## Definition of Done

Use the cheapest sufficient proof and report the exact commands run:

1. Logic change: reproduce with a failing Swift Testing test, fix it, then run
   `scripts/test.sh <AppName>`.
2. Swift source change: run `scripts/lint.sh`.
3. App change: run `scripts/build.sh <AppName>`.
4. UI change: launch the built app and inspect the changed flow. Automated
   tests do not prove visual quality.
5. Harness or cross-app change: run `scripts/verify.sh` and
   `scripts/test-harness.sh`.
6. Release: run `scripts/release.sh <AppName> <version>` only after the app has
   been manually exercised and the owner has authorized publication.

Never claim a command passed without running it. Never weaken or delete a test
to make a change green.

## Swift and macOS Rules

- SwiftUI first; use AppKit only for capabilities SwiftUI does not expose.
- Use Swift 6 language mode and strict concurrency.
- Prefer value types and plain functions. Add an observable model only when the
  view has meaningful state or behavior.
- Keep `body` declarative; file, image, metadata, and other testable operations
  belong in small non-view types.
- Use structured concurrency. Do not introduce `DispatchQueue` or
  `@unchecked Sendable` to silence diagnostics.
- Use platform-native controls, menus, keyboard shortcuts, drag and drop, file
  pickers, accessibility labels, and undo where they improve the one core job.
- Avoid persistence unless the tool truly needs it. Prefer user-selected files
  and standard macOS storage APIs.
- Do not add sandbox entitlements, signing capabilities, network domains, or
  production credentials without explicit owner approval.

## Scope and Git Safety

Implement exactly the requested tiny task. Put adjacent ideas in the handoff,
not the diff. Preserve unrelated dirty work byte-for-byte and never use
destructive Git commands to clean the checkout.

For non-trivial work after initial repository bootstrap, use a task branch or
isolated worktree. Keep commits narrow. Public releases and repository-setting
changes are publication actions and require explicit owner authorization.
