<p align="center">
  <img src="Documentation/AppIcon.png" width="112" alt="Grain app icon">
</p>

<h1 align="center">Grain</h1>

<p align="center">
  Compare enhanced image variants, catch fidelity changes, choose the best
  result, and preserve the original metadata. Image processing stays on your Mac.
</p>

<p align="center">
  <a href="https://github.com/BedirT/Grain/releases/download/Grain-v0.1.0/Grain-0.1.0.zip"><strong>Download Grain 0.1.0</strong></a>
  &middot; macOS 14 or newer
</p>

![Grain comparing an original image with two enhanced variants](Documentation/Screenshots/comparison-workspace.png)

## What Grain Does

Image enhancement tools can make a photo look sharper while quietly changing
a face, object, texture, or small detail. Grain puts the original and every
enhanced version side by side so you can decide which result is actually worth
keeping.

- Compare variants in **Grid**, **Pair**, **Flicker**, and **Diff** views.
- Zoom and navigate every image with native trackpad gestures.
- Review **Looks**, **How Close**, and **Overall** together.
- Screen fidelity before visual quality influences the recommendation.
- Choose the keeper yourself. Grain never replaces the final decision.
- Copy the original metadata into a new copy without overwriting either input.

## How It Works

1. Add the original image and one or more enhanced variants.
2. Confirm which image is the original.
3. Compare the images directly and review Grain's local analysis.
4. Mark the variant you want to keep.
5. Review the transferable tags and save a new copy with the original metadata.

![Grain showing Looks, How Close, and Overall for every candidate](Documentation/Screenshots/scores.png)

## Analysis Packs

Choose how much local analysis Grain should prepare:

| Pack | Best for |
|---|---|
| **Essential** | Faster everyday comparisons. |
| **Balanced** | Portraits and group photos with additional face-preservation checks. |
| **Full** | Slower, deeper investigation when a result needs more evidence. |

Balanced is the recommended default. Pack setup happens once, downloaded
resources are reused, and you can switch packs later from the gear menu.

Grain's scores are comparison aids, not probabilities or universal quality
ratings. A candidate that fails the selected pack's fidelity checks cannot
become the automatic recommendation.

## Install

1. Download [`Grain-0.1.0.zip`](https://github.com/BedirT/Grain/releases/download/Grain-v0.1.0/Grain-0.1.0.zip).
2. Expand it and move `Grain.app` to `Applications`.
3. Control-click Grain and choose **Open** the first time macOS asks you to
   confirm it.

The current release is ad-hoc signed rather than notarized. Grain bundles its
first-run installer, so you do not need Python, Homebrew, `uv`, or Terminal.

### Requirements

- macOS 14 Sonoma or newer.
- Apple silicon recommended for local model inference.
- Internet access during initial analysis-pack setup.
- Approximately 3 GB for Essential, 4 GB for Balanced, or 6-8 GB for Full.

## Local and Safe by Design

- Images and metadata are processed on your Mac and are never uploaded.
- Grain has no account, analytics, ads, or telemetry.
- Network access is used only to install the selected local analysis runtime
  and model weights.
- The original and keeper are never overwritten.
- Metadata is written only to a new destination you choose.
- The keeper's image data, format, dimensions, color profile, and orientation
  remain intact while transferable EXIF, GPS, IPTC, TIFF, and XMP fields are
  copied from the original.

## Development

Grain is a Swift 6 and SwiftUI app with a pinned local Python analysis worker.
Build and test the app with:

```sh
scripts/verify.sh
```

Prepare or check the full local research runtime with:

```sh
scripts/setup-grain-analysis.sh
scripts/setup-grain-analysis.sh --check
```

The detailed scoring, alignment, fidelity-gate, identity-check, and calibration
contract lives in [the analysis methodology](sim_tool_research.md). See the
[changelog](CHANGELOG.md) for release history.

## License

[MIT](LICENSE)
