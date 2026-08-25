# Grain - Agent Operating Manual

Grain is a focused native macOS utility for comparing enhanced image variants,
screening fidelity, choosing a keeper, and copying the original metadata into a
new output file.

## Product Boundary

Keep Grain focused on this one workflow. It has one primary SwiftUI window, no
accounts, backend, analytics, ads, telemetry, or image uploads. Network access
is limited to installing the local analysis runtime and model weights.

Third-party analysis dependencies are allowed when they materially improve the
comparison job. Prefer Apple frameworks when they provide equivalent behavior.
Do not add unrelated image editing, library management, cloud storage, or batch
workflow features here.

## Repository Shape

| Path | Purpose |
|---|---|
| `Sources/Grain/` | SwiftUI app and testable implementation. |
| `Sources/Grain/Analysis/` | Pinned local Python research worker. |
| `Tests/GrainTests/` | Swift Testing coverage for non-visual behavior. |
| `Resources/` | App icon source assets. |
| `Documentation/` | Screenshots and documentation assets. |
| `scripts/` | Build, test, package, analysis setup, and release commands. |
| `dist/` | Generated app bundles and archives. Never commit it. |

Keep code in the app target until real complexity requires extraction. Do not
create Domain, Data, DesignSystem, Core, or Utilities modules by default.

## Definition of Done

Use the cheapest sufficient proof and report the exact commands run:

1. Logic change: reproduce with a failing Swift Testing test, fix it, then run
   `scripts/test.sh`.
2. Python analysis change: run the focused worker tests under
   `Sources/Grain/Analysis`.
3. Swift source change: run `scripts/lint.sh` and `scripts/build.sh`.
4. UI change: launch the built app and inspect the changed flow. Automated
   tests do not prove visual quality.
5. Repository or packaging change: run `scripts/verify.sh` and
   `VERSION=0.0.0 scripts/package.sh`.
6. Release: run `scripts/release.sh <version>` only after manual exercise and
   explicit owner authorization.

Never claim a command passed without running it. Never weaken or delete a test
to make a change green.

## Swift and macOS Rules

- SwiftUI first; use AppKit only for capabilities SwiftUI does not expose.
- Use Swift 6 language mode and strict concurrency.
- Prefer value types and plain functions. Add an observable model only when the
  view has meaningful state or behavior.
- Keep `body` declarative. File, image, metadata, and other testable operations
  belong in small non-view types.
- Use structured concurrency. Do not introduce `DispatchQueue` or
  `@unchecked Sendable` to silence diagnostics.
- Prefer native controls, menus, shortcuts, drag and drop, file pickers,
  accessibility labels, and undo where they improve the core job.
- Do not add signing capabilities, production credentials, or new network
  domains without explicit owner approval.

## Scope and Git Safety

Implement exactly the requested task. Put adjacent ideas in the handoff, not
the diff. Preserve unrelated dirty work byte-for-byte and never use destructive
Git commands to clean the checkout.

For non-trivial work, use a task branch or isolated worktree. Keep commits
narrow. Public releases and repository-setting changes require explicit owner
authorization.
