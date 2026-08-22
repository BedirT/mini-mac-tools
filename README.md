# Mini Mac Tools

Tiny, native macOS utilities. Each app does one thing, uses SwiftUI, and stays
small enough to understand in one sitting.

No accounts. No analytics. No Electron. No App Store. Just focused Mac tools
that run locally and can be downloaded from GitHub Releases.

## Tools

| Tool | What it does | Download |
|---|---|---|
| [Grain](Apps/Grain/README.md) | Compare an original image with enhanced variants, review fidelity and detail, and write the original metadata into a new copy of the keeper. | [Download 0.1.0](https://github.com/BedirT/mini-mac-tools/releases/download/Grain-v0.1.0/Grain-0.1.0.zip) |

## Grain

[![Grain comparing an original image with two enhanced variants](Apps/Grain/Documentation/Screenshots/comparison-workspace.png)](Apps/Grain/README.md)

Grain keeps the visual investigation interactive while its local analysis runs.
Compare variants in Grid, Pair, Flicker, or Diff, inspect Looks, How Close, and
Overall together in Scores, choose the keeper yourself, then save a new copy
with the original's transferable metadata. Images and inference stay on the
Mac.

[Read about Grain](Apps/Grain/README.md) ·
[Download Grain 0.1.0](https://github.com/BedirT/mini-mac-tools/releases/download/Grain-v0.1.0/Grain-0.1.0.zip)

## Principles

- **Super tiny:** one app, one job, one primary surface.
- **Mac native:** Swift, SwiftUI, and Apple frameworks.
- **Local first:** your files stay on your Mac.
- **Independently shippable:** every tool has its own package, version, and
  GitHub release.
- **Honest dependencies:** third-party packages are acceptable when they
  materially enable a tool's one narrow job. Grain uses pinned Python model
  packages and local weights for research-backed recommendations.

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

### Grain research worker

Grain's SwiftUI app runs a fast native visual preview and launches a local
Python worker under
`Apps/Grain/Sources/Grain/Analysis` that implements the tiered methodology from
[`sim_tool_research.md`](sim_tool_research.md): fixed alignment and
re-degradation, TOPIQ-NR Looks, aligned/re-degraded LPIPS-AlexNet How Close,
and an Overall harmonic index. Balanced adds group-aware AdaFace; Full adds
round-trip DISTS, worst-patch DISTS, DreamSim, and the deeper quality audit.
Only these research results can drive the recommendation, after the selected
tier's fidelity gate; if the runtime is missing, Grain fails closed and shows
setup instructions.

The worker setup uses `uv` and pinned Python 3.11 dependencies. The selected
pack downloads only the model weights it needs; the Full pack adds DreamSim,
ID-Sim, and the deeper audit resources. Run its checks from the repository
root with:

```sh
scripts/setup-grain-analysis.sh
scripts/setup-grain-analysis.sh --check
```

Package and model downloads are the only expected network activity. Image
decoding, comparison, inference, and metadata transfer stay on the Mac. The
selected pack is persisted after setup and can be changed from Grain's gear
menu. See the [Grain README](Apps/Grain/README.md) for cache behavior, tier
trade-offs, the metadata safety boundary, and calibration guidance.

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
