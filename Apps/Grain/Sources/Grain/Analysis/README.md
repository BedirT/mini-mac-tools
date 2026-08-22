# Grain Research Worker Runtime

This directory contains the JSON worker used by Grain's tiered research
comparison pipeline. The Swift app launches it for recommendations; its native
SSIM path is only a quick visual preview.

## Pack contract

All packs normalize, lightly align, and apply the same fixed re-degradation
before comparing an enhancement with its original. The fast, user-facing
signals are:

- **Looks:** TOPIQ-NR, where a higher display index means the candidate looks
  better to the no-reference quality model.
- **How Close:** aligned/re-degraded LPIPS-AlexNet, where a higher display
  index means the candidate remains closer to the original evidence.

These are monotonic, uncalibrated indices, not probabilities or universal
percentages. **Overall** is their weighted harmonic combination, using 40%
Looks and 60% How Close. The fidelity gate is evaluated before Overall can
influence a recommendation.

The selected pack determines how much additional evidence is loaded:

| Pack | Additional evidence |
|---|---|
| **Essential** | TOPIQ-NR and LPIPS-AlexNet only. Fastest path; no face identity model. |
| **Balanced** | Essential plus one-to-one AdaFace matching for all reliable faces. Face counts and the weakest matched face are preserved for portraits and group photos. |
| **Full** | Balanced plus DISTS round-trip and worst-patch audit, DreamSim, MUSIQ, CLIP-IQA+, and optional ID-Sim. |

The worker emits measurements only. Swift applies the selected pack's fidelity
gate and ranks passing candidates, and it never copies metadata or mutates
input files. Added, missing, or unreliable group-photo faces remain visible as
review warnings rather than being averaged away.

The packaged app includes `uv` and calls `bootstrap_runtime.sh` automatically
when the local runtime is absent. It installs into
`~/Library/Application Support/Grain/Runtime` and does not expose missing
Python imports to the user.

For source development, create the reproducible local runtime from the
repository root with:

```sh
scripts/setup-grain-analysis.sh
```

The setup script uses Python 3.11 and `uv`, creates or reuses `uv.lock`, and
keeps the environment at `.venv/`. It also checks out the official
`mk-minchul/AdaFace` repository at a fixed commit and downloads its official
`ir50_ms1mv2` R50/MS1MV2 checkpoint. Downloaded caches and setup artifacts are
ignored by Git.

Use `--check` for an offline readiness check:

```sh
scripts/setup-grain-analysis.sh --check
```

The script defaults to `~/Library/Application Support/Grain/Models` for model
caches and a sibling `AdaFace` directory for the face model, matching the Swift
host. Set `GRAIN_RUNTIME_ROOT`, `GRAIN_MODEL_ROOT`, or `GRAIN_ADAFACE_ROOT`
before running it to use another local location.

The first analysis for a selected pack may download only that pack's remaining
model weights: TOPIQ-NR's ResNet-50 backbone and metric head plus LPIPS-AlexNet
for Essential, AdaFace for Balanced,
and the deeper DISTS/DreamSim/MUSIQ/CLIP-IQA+/ID-Sim resources for Full. The
downloaded pack choice is persisted by the Swift host, so the first-run setup
prompt is not repeated after a successful installation. These downloads remain
local; the worker does not upload selected images.
