<p align="center">
  <img src="Documentation/AppIcon.png" width="112" alt="Grain app icon">
</p>

<h1 align="center">Grain</h1>

<p align="center">
  A Mac app I made to compare AI-enhanced versions of old photos and figure
  out what actually stayed true to the original.
</p>

<p align="center">
  <a href="https://github.com/BedirT/Grain/releases/download/Grain-v0.1.0/Grain-0.1.0.zip"><strong>Download Grain 0.1.0</strong></a>
  &middot; macOS 14 or newer
</p>

![Grain comparing an original image with two enhanced variants](Documentation/Screenshots/comparison-workspace.png)

## Why I Made This

I have old, blurry images that I want to clean up and enhance. I try them with
GPT Image, Gemini, Adobe Firefly, and other tools, and they can produce versions
that look much better at first glance.

The problem is that I cannot always tell what was genuinely recovered and what
was simply made up. A face may look sharp but no longer look like the same
person. Small objects, textures, and expressions can change. Sometimes an image
looks realistic until I compare it closely with the original.

I did not want another tool that enhances the image for me. I wanted a way to
investigate the results properly myself: put every version beside the original,
zoom in, flicker between them, inspect the changed areas, look at a few useful
measurements, and then make my own decision.

So I made Grain.

## What I Use It For

- Compare results from different image-enhancement tools in one place.
- Check whether faces still look like the actual people in the original.
- Look for details that may have been invented, removed, or changed.
- Separate "this looks nicer" from "this still looks like the same image."
- Pick the version I trust most instead of automatically accepting a score.
- Carry the original photo metadata into a new copy of the version I keep.

## Comparing Images

Grain has a few different ways to investigate the same set of images:

- **Grid** shows the original and all versions together.
- **Pair** gives two images more room for close inspection.
- **Flicker** switches between images so movement and changed details stand out.
- **Diff** highlights areas that changed.
- **Scores** keeps Looks, How Close, and Overall visible for every version.

You can pinch to zoom and use two-finger scrolling to move around the images.
The measurements are there to help with the investigation, not to make the
final choice for you.

![Grain showing Looks, How Close, and Overall for every candidate](Documentation/Screenshots/scores.png)

## Using Grain

1. Add the original image and one or more enhanced versions.
2. Confirm which one is the original.
3. Compare them in Grid, Pair, Flicker, Diff, and Scores.
4. Mark the version you want to keep.
5. Review the metadata and save a new copy.

Grain never overwrites the original or the enhanced image you picked.

## Analysis Packs

You can choose how deep Grain should go when checking the images:

| Pack | When I would use it |
|---|---|
| **Essential** | A quicker everyday comparison. |
| **Balanced** | Portraits and group photos where I care about the faces. |
| **Full** | A slower, deeper check when I am unsure about a result. |

Balanced is the default I recommend. Grain prepares a pack once, reuses what
it downloaded, and lets you switch later from the gear menu.

The scores are not probabilities or a promise that an image is correct. If a
version does not stay close enough to the original, Grain will not recommend it
just because it looks cleaner or sharper.

## Install

1. Download [`Grain-0.1.0.zip`](https://github.com/BedirT/Grain/releases/download/Grain-v0.1.0/Grain-0.1.0.zip).
2. Expand it and move `Grain.app` to `Applications`.
3. Control-click Grain and choose **Open** the first time macOS asks you to
   confirm it.

The current release is ad-hoc signed rather than notarized. Grain includes its
own first-run setup, so you do not need Python, Homebrew, `uv`, or Terminal.

### Requirements

- macOS 14 Sonoma or newer.
- Apple silicon recommended for local model checks.
- Internet access during the first analysis-pack setup.
- Approximately 3 GB for Essential, 4 GB for Balanced, or 6-8 GB for Full.

## Your Images Stay on Your Mac

Grain does not upload your images or metadata. It has no account, analytics,
ads, or telemetry. The only network use is downloading the local analysis
tools and model files you choose to install.

When you merge metadata, Grain creates a new file in a location you choose. It
keeps the selected image's format, dimensions, color profile, and orientation,
then copies the transferable EXIF, GPS, IPTC, TIFF, and XMP fields from the
original.

## Working on Grain

Grain is built with Swift 6 and SwiftUI, with a local Python worker for the
deeper image checks.

```sh
scripts/verify.sh
```

To prepare or check the full local analysis setup:

```sh
scripts/setup-grain-analysis.sh
scripts/setup-grain-analysis.sh --check
```

I keep the technical details about the measurements and thresholds in the
[analysis methodology](sim_tool_research.md). Release history is in the
[changelog](CHANGELOG.md).

## License

[MIT](LICENSE)
