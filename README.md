# Mini Mac Tools

Tiny, native macOS utilities. Each app does one thing, uses SwiftUI, and stays
small enough to understand in one sitting.

No accounts. No analytics. No Electron. No App Store. Just focused Mac tools
that run locally and can be downloaded from GitHub Releases.

## Tools

The toolbox is empty on purpose. The first tool is coming next.

| Tool | What it does | Download |
|---|---|---|
| _Coming soon_ | Compare enhanced copies of an image and carry the original metadata into the copy you keep. | - |

## Principles

- **Super tiny:** one app, one job, one primary surface.
- **Mac native:** Swift, SwiftUI, and Apple frameworks.
- **Local first:** your files stay on your Mac.
- **Independently shippable:** every tool has its own package, version, and
  GitHub release.
- **No dependency habit:** a small standard-library solution beats a framework.

## For Developers

Requirements: macOS 14 or newer and a current Xcode installation.

```sh
# Check the machine and repository
scripts/doctor.sh

# Create a tool
scripts/new-app.sh "Example Tool" com.example.example-tool

# Verify one tool or the whole toolbox
scripts/verify.sh ExampleTool
scripts/verify.sh

# Build a distributable app archive
scripts/package.sh ExampleTool
```

Open an app's `Package.swift` in Xcode for SwiftUI previews and interactive
development. The repository contract and tiny-app constraints live in
[`AGENTS.md`](AGENTS.md).

## Installing a Release

Download an app's `.zip` from its GitHub Release, expand it, and move the app to
`Applications`. Early builds may be ad-hoc signed; macOS may require using
**Open** from the app's context menu the first time. Release notes will say when
a build is Developer ID signed and notarized.

## License

The harness and apps in this repository are available under the
[MIT License](LICENSE).

