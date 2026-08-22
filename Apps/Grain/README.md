<p align="center">
  <img src="Documentation/AppIcon.png" width="112" alt="Grain app icon">
</p>

# Grain

Grain is a local macOS utility for comparing an original image with enhanced
variants, choosing the copy to keep, and carrying the original image's
metadata into a new copy of that keeper.

The app has one important safety rule: fidelity is screened before visual
detail is used to recommend a candidate. A sharper image that invents a face,
object, or texture must not automatically beat a less polished image that
still explains the original pixels.

[Download Grain 0.1.0](https://github.com/BedirT/mini-mac-tools/releases/download/Grain-v0.1.0/Grain-0.1.0.zip)

## Screenshots

### Compare the images directly

![Grain's Grid view comparing an original image with two enhanced variants](Documentation/Screenshots/comparison-workspace.png)

Grid, Pair, Flicker, and Diff remain usable while local analysis is running.
Trackpad pinch-to-zoom and two-finger navigation work across the image views.

### Judge every score side by side

![Grain's Scores view comparing Looks, How Close, and Overall indices](Documentation/Screenshots/scores.png)

Scores presents every candidate together. Grain applies the fidelity gate
before ranking and clearly separates **Looks**, **How Close**, and the combined
**Overall** index.

The documentation screenshots use a synthetic person-and-dog photograph and
illustrative scores. They do not contain a personal image or claim benchmark
results.

## Requirements

- macOS 14 Sonoma or newer.
- Apple silicon is recommended for local model inference.
- Internet access during initial analysis-pack setup. Images are not uploaded.
- Approximately 3 GB for Essential, 4 GB for Balanced, or 6-8 GB for Full.

## Install

1. Download `Grain-0.1.0.zip` from the
   [Grain 0.1.0 release](https://github.com/BedirT/mini-mac-tools/releases/tag/Grain-v0.1.0).
2. Expand the archive and move `Grain.app` to `Applications`.
3. Because this first release is ad-hoc signed rather than notarized, Control-click
   Grain and choose **Open** the first time macOS asks you to confirm it.
4. Add an original and at least one enhanced variant, choose the original in
   the short confirmation dialog, then select an analysis pack when prompted.

Grain bundles its first-run installer. You do not need Python, Homebrew, `uv`,
or Terminal to use the downloaded app.

## Analysis Pipeline

There are two analysis implementations in this checkout. They are deliberately
described separately because their scores are not interchangeable.

### Native preview

The SwiftUI app generates a fast native preview while the research models run:

1. Images are decoded as sRGB thumbnails and compared at a common size.
2. Structural similarity is measured over local patches, with the 95th
   percentile patch reported as the worst region.
3. The preview highlights likely changed regions for immediate visual review.

These are transparent preview metrics implemented in Swift. They are not
DISTS, DreamSim, AdaFace, ID-Sim, TOPIQ-NR, MUSIQ, or CLIP-IQA values. The
methodology popover makes this distinction explicit, and native values never
select or recommend a keeper.

### Research worker and analysis packs

`Sources/Grain/Analysis/analysis_engine.py` is the JSON-in/JSON-out Python
worker launched by the Swift app. It implements the pipeline described in
[`sim_tool_research.md`](../../sim_tool_research.md), and its results drive the
Scores view and recommendation. If the runtime is unavailable, Grain displays
the setup failure and makes no recommendation.

Every pack uses the same input preparation before measuring a candidate:

1. **Normalize and align.** Images are EXIF-transposed, converted to RGB, and
   compared at a common view. The worker permits only a small affine change:
   about 2% scale, 2 degrees rotation, and 2% translation. It does not use
   non-rigid warping. A candidate with an aspect-ratio difference of 1% or more
   is marked as not matching.
2. **Re-degrade.** The candidate is resized back to the original image's
   dimensions before the fast closeness comparison. The same fixed operation is
   used for every candidate; the worker does not infer a candidate-specific
   blur, noise, or compression model.
3. **Measure the two user-facing signals.** TOPIQ-NR supplies the no-reference
   **Looks** signal. Aligned, re-degraded LPIPS-AlexNet supplies the perceptual
   **How Close** signal. Both are exposed as monotonic display indices, not
   calibrated probabilities or universal percentages.

The selected pack controls the expensive parts of the analysis:

| Pack | What it measures | Best for |
|---|---|---|
| **Essential** | TOPIQ-NR Looks and aligned/re-degraded LPIPS-AlexNet How Close. No face identity model. | Fast screening and everyday comparisons. |
| **Balanced** | Essential, plus one-to-one AdaFace matching for every reliable detected face. Group images use face-count/match checks and the weakest matched face, not an average that can hide one changed person. | The recommended default for portraits and group photos. |
| **Full** | Balanced, plus round-trip DISTS, worst-patch DISTS, DreamSim, and the deeper MUSIQ, CLIP-IQA+, and optional ID-Sim audit signals. | Slow, detailed investigation when a candidate needs stronger evidence. |

The display **Overall** index is a weighted harmonic combination of Looks and
How Close, with weights of 40% and 60% respectively. It rewards a candidate
that is good on both dimensions instead of allowing one high score to hide a
poor score on the other. Overall is only used after the selected pack's
fidelity gate: a candidate that fails aspect, closeness, or applicable face
preservation checks can still be inspected, but it cannot become the automatic
recommendation. These indices are intentionally called indices until they are
calibrated against blinded human judgments.

The research worker returns measurements and does not copy metadata, mutate
input files, or make the winner decision itself. Swift applies the tier-specific
fidelity gate first, then ranks passing candidates by Overall, with the deeper
audit values available as supporting evidence and tie-breakers. A group photo
with an added, missing, or unreliable face is surfaced for review rather than
silently treated as a successful match.

## Local Analysis Setup

After the native previews are ready, Grain asks once which local analysis pack
to prepare. The choice is stored in app state, so a completed setup is reused
on later launches instead of asking again. Switch packs at any time from the
gear menu in the top toolbar. The picker shows the pack's estimated download
size and capability trade-off; cached runtimes and model weights are reused,
and switching to a lighter pack does not delete files already downloaded for a
larger pack.

Setup and inference appear in a non-modal progress shelf, so Grid, Pair,
Flicker, Diff, tag review, keeper selection, and metadata transfer remain
usable. Grain reports the model or candidate stage currently running, displays
downloaded and total bytes when a downloader exposes them, resumes interrupted
downloads, and verifies hashes before loading. Other upstream loaders report an
explicit stage and elapsed time rather than pretending that an unknown wait is
percentage progress.
Users do not need Python, Homebrew, `uv`, or a terminal. Runtime and model files
live under `~/Library/Application Support/Grain` and inference runs locally.

## Developer Setup

The Swift app itself needs macOS 14 or newer and Xcode. Build or verify it from
the repository root:

```sh
scripts/verify.sh Grain
```

Source development of the research worker requires
[uv](https://docs.astral.sh/uv/). From the repository root, install the pinned
Python 3.11 environment, official AdaFace source, and checkpoint with:

```sh
scripts/setup-grain-analysis.sh
scripts/setup-grain-analysis.sh --check
```

`uv sync` installs the pinned or bounded research dependencies from
`pyproject.toml`:

- `torch` and `torchvision` for model execution;
- `pyiqa==0.1.13`, providing DISTS, TOPIQ-NR, MUSIQ, and CLIP-IQA+;
- the Full-only optional group adds `dreamsim==0.2.1` and `id-sim` from its
  pinned Git revision;
- `opencv-python-headless` for the small rigid alignment;
- `gdown` used by upstream model downloaders.

The first real analysis lazily downloads the selected pack's remaining model
weights. Essential downloads TOPIQ-NR's ResNet-50 backbone and metric head,
plus LPIPS-AlexNet; Balanced adds the AdaFace source/checkpoint; Full installs
its optional Python group and adds the deeper DISTS, DreamSim, MUSIQ,
CLIP-IQA+, and optional ID-Sim resources. The worker runs on CPU for
consistent macOS support. Torch, Hugging Face, pyiqa, DreamSim, ID-Sim, and
LPIPS caches are redirected beneath the request's `model_root`, rather than
mixed with unrelated global model caches. Completed DreamSim extraction
archives are removed when they are no longer needed.

The setup script and Swift wrapper use
`~/Library/Application Support/Grain/Models` as the default `model_root`, and
place AdaFace beside it. Set `GRAIN_MODEL_ROOT` or `GRAIN_ADAFACE_ROOT` to use
other locations. The wrapper finds the source environment's `.venv/bin/python3`;
`GRAIN_PYTHON` or
`GRAIN_PYTHON_PATH` can override the Python executable when needed.

The setup script pins the official AdaFace source and installs this checkpoint:

```text
$GRAIN_ADAFACE_ROOT/pretrained/adaface_ir50_ms1mv2.ckpt
```

Balanced and Full install and run AdaFace when the image contains reliable
faces. If the selected pack's face model cannot be prepared, the UI reports
setup failure rather than treating identity as a zero score. Essential never
waits for the face model.

## Use Grain

1. Choose **Add images** or drop the original and one or more variants onto the
   window.
2. Grain shows every imported image and asks you to choose the original. No
   preview or model analysis begins until you select one and confirm **Use as
   original & analyze**. Changing the original later uses the same confirmation
   step before recalculating.
3. Inspect the variants in **Grid**, **Pair**, **Flicker**, **Diff**, or
   **Scores**. Pinch on the trackpad to zoom, then use two-finger scrolling to
   navigate the zoomed images with native momentum, up to 6400%. The toolbar
   zoom controls and flicker space-bar shortcut remain available. The Diff view
   outlines the worst native-comparison patch when available.
4. Use **Keep** to choose the destination candidate. A recommendation is only
   made among candidates that pass the selected pack's fidelity gate; the
   Overall index never bypasses a failed gate, and the final keeper choice
   remains under your control.
5. Use **Review tags** to inspect the source fields, then choose
   **Merge metadata**. Grain shows an in-app confirmation before opening a save
   panel.
6. Save the result as a new file. The default name is
   `<keeper>-with-metadata.<extension>`.

The transfer uses ImageIO's copy-from-source path so the keeper's encoded image
data, format, dimensions, color profile, and orientation stay intact. It merges
the original's EXIF, GPS, IPTC, TIFF, and XMP metadata while filtering source
technical geometry, orientation, and profile tags. The original and keeper are
never overwritten. The summary count describes transferable fields; unknown or
format-specific tags may still be rejected by the destination format.

## Privacy and File Safety

Grain has no account, telemetry, analytics, or image upload service. The Swift
app reads user-selected files locally and keeps the comparison state in memory.
Metadata transfer is a local ImageIO operation and writes only the destination
file chosen in the save panel.

The research setup is the exception to the no-network-at-runtime assumption:
`uv sync` and the first model-backed analysis may contact Python package and
model hosts to download dependencies and weights. Once installed, image
decoding, comparison, and model inference run locally. Grain does not send
the selected images to a remote API.

## Calibration Caveat

Looks, How Close, and Overall are uncalibrated screening indices, not universal
truth, probabilities, or percentages. Their ranges and the fidelity thresholds
depend on image type, degradation, and what counts as an unacceptable
hallucination. Calibrate them against a blinded human faithfulness set of
representative images, ideally roughly 100-200 examples, and report pass rate
separately from quality among passed images. Never treat a high no-reference
Looks score as evidence that identity or structure was preserved.

## Verification

Run the repository's full Grain check after Swift changes:

```sh
scripts/verify.sh Grain
```

This runs the repository doctor, Swift-format lint, Swift Testing tests, and a
Swift build. Run the Python worker checks after changing the research worker:

```sh
cd Apps/Grain/Sources/Grain/Analysis
uv run python -m unittest -v test_analysis_engine.py
uv run python analysis_engine.py --check
```

UI changes still require manually launching the built app and exercising the
drop/import, comparison, metadata review, confirmation, and save flows. Green
unit tests do not prove that the visual comparison or metadata workflow is
usable.

Bundle identifier: `com.bedirt.grain`

Release history: [CHANGELOG.md](CHANGELOG.md)
