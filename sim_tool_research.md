# Grain image comparison methodology

Grain compares an original image `x` with one or more enhanced candidates
`y`. The product must stay useful for interactive investigation, so it uses a
tiered pipeline: a fast evidence-preserving path for everyday comparisons and
a deeper audit when the user asks for it.

The central rule is unchanged across tiers:

> **Apply the fidelity gate before ranking visual quality.**

A candidate that looks sharper but invents a face, object, or texture must not
automatically beat a less polished candidate that still explains the original
evidence. A combined score is useful for ordering candidates that pass the
gate; it is not allowed to override the gate.

## 1. Shared image preparation

Every tier uses the same preparation so that a model cannot win because it was
given a more convenient comparison:

1. Convert both images to RGB in a common sRGB view and apply EXIF orientation.
2. Preserve the original crop and aspect ratio.
3. Correct only small translation, rotation, and scale differences. The
   alignment may use a small affine transform, but never non-rigid warping.
   Non-rigid warping could hide changed facial or object geometry.
4. Apply one fixed re-degradation operation to the candidate before the
   pixel-evidence comparison. Resize it to the original resolution and apply
   the same known blur, compression, or noise operation to every candidate.
   Do not optimize the degradation separately for each model.

This alignment and re-degradation step is required for the fast LPIPS signal
and for the Full DISTS audit. It is more meaningful than directly comparing a
blurry low-resolution input with a sharp high-resolution output.

## 2. Analysis packs

The user chooses one local analysis pack. The choice is persisted after setup,
and the gear menu can be used to switch packs later. A lighter pack must not
silently load the Full audit just to produce its normal score.

| Pack | Required measurements | Intended use |
|---|---|---|
| **Essential** | TOPIQ-NR for Looks and aligned/re-degraded LPIPS-AlexNet for How Close. | Fastest useful comparison without identity-model setup. |
| **Balanced** | Essential plus group-aware AdaFace for every reliable detected face. | Recommended everyday pack, especially for portraits and groups. |
| **Full** | Balanced plus round-trip DISTS, worst-patch DISTS, DreamSim, the MUSIQ/CLIP-IQA+ quality audit, and optional ID-Sim for an identifiable subject. | Deep investigation when the fast result needs more evidence. |

The packs share the same user-facing score contract. Full may expose more raw
diagnostics and use them as tie-breakers, but it must not make the fast packs
wait for DISTS, DreamSim, or the larger quality ensemble.

## 3. Fast evidence signals

### A. Looks: TOPIQ-NR

TOPIQ-NR is a no-reference image-quality model. It supplies the **Looks**
signal: a higher value means the model judges the candidate's visible quality
more favorably. Looks says nothing by itself about identity or faithfulness.
See [TOPIQ: A Top-down Approach from Semantics to Distortions](https://arxiv.org/abs/2308.03060)
for the model rationale.

The app maps the raw model value to a monotonic display index. Until a blinded
human calibration set exists, the UI must call it an **index**, not a
probability, confidence, or universal percentage.

### B. How Close: aligned/re-degraded LPIPS-AlexNet

Compute the perceptual distance between the original and the aligned,
re-degraded candidate:

```text
LPIPS-AlexNet(original, D(aligned(candidate)))
```

LPIPS is a distance, so lower raw distance is closer. Grain maps it
monotonically to a higher **How Close index** for display. This is not a
substitute for identity recognition, and it must not be computed by naively
padding or resizing two images without the shared preparation above.

For Balanced and Full, reliable face evidence is included in the closeness
assessment when faces are present. A missing or added face is a preservation
failure, not a low identity number that can be averaged away.

## 4. Group-aware identity evidence

When the selected pack includes AdaFace, detect all reliable faces in both the
original and candidate. Pair faces one-to-one using normalized image position
and do not reuse a face. Require the expected count and a valid pairing before
calling the face set preserved.

For a valid group match, report every pair for inspection and use the weakest
matched AdaFace cosine as the conservative identity signal. The minimum is
intentional: one changed person must remain visible even if the other faces
are nearly identical. Do not average all faces into a reassuring group score.
AdaFace's quality-adaptive face recognition objective is described in
[AdaFace: Quality Adaptive Margin for Face Recognition](https://arxiv.org/abs/2204.00964).

If no reliable faces are detected, AdaFace is not evidence for that image and
must not be represented as zero. If detection is uncertain or the count does
not match, show a review warning and block automatic recommendation for the
applicable face-preservation gate.

## 5. Full audit signals

Full adds the slower signals below. They are evidence and tie-breakers, not a
replacement for the shared score contract.

### A. Round-trip DISTS

```text
DISTS(original, D(aligned(candidate)))
```

Compute whole-image DISTS and a worst-region statistic, such as the
95th-percentile distance over overlapping patches. DISTS is useful for
structure and texture consistency and is relatively tolerant of harmless
texture resampling. A high worst-patch distance can expose a small hallucinated
region that a whole-image mean would hide. See the original DISTS paper for
the metric rationale: [Image Quality Assessment: Unifying Structure and
Texture Similarity](https://arxiv.org/abs/2004.07728).

### B. DreamSim

```text
DreamSim(original, candidate)
```

Use DreamSim on the normalized whole-image view. It adds holistic evidence
about foreground, object pose, layout, color, and semantic content that local
perceptual metrics can miss. DreamSim is a Full audit signal, not a reason to
make Essential or Balanced slow. See [DreamSim: Learning New Dimensions of
Human Visual Similarity using Synthetic Data](https://proceedings.neurips.cc/paper_files/paper/2023/hash/9f09f316a3eaf59d9ced5ffaefe97e0f-Abstract-Conference.html).

### C. ID-Sim for identifiable subjects

Use ID-Sim only when the image has a meaningful identifiable subject, such as
a person, animal, car, building, product, or artwork. Skip it for generic
textures and abstract scenes. ID-Sim is additional subject evidence; it does
not turn an image without a reliable subject into an identity score. See
[ID-Sim: An Identity-Focused Similarity Metric](https://arxiv.org/abs/2604.05039)
for the subject-similarity rationale.

### D. Additional no-reference quality audit

Full may run MUSIQ and CLIP-IQA+ alongside TOPIQ-NR. Their raw scales differ,
so any aggregate quality diagnostic must use ranks over the complete candidate
set rather than averaging raw values. These diagnostics are not allowed to
outvote the fidelity gate or to silently replace the user-facing Looks index.

## 6. User-facing scores and decision order

The Scores view reports three display values:

```text
Looks      = monotonic TOPIQ-NR display index                 higher is better
How Close  = monotonic LPIPS closeness, with face evidence    higher is better
Overall    = weighted harmonic(40% Looks, 60% How Close)     higher is better
```

The weighted harmonic mean is deliberate. It makes a weak dimension pull the
combined result down instead of allowing a very high Looks score to conceal a
poor closeness result. It is not a calibrated probability of preservation.

Swift applies the decision in this order:

1. Reject candidates that fail the selected tier's structural/aspect and
   evidence-preservation gate. Balanced and Full also require a preserved face
   set when reliable faces are present. Full can use its DISTS and patch audit
   for the deeper gate.
2. Among candidates that pass, rank by Overall.
3. Use the Full audit values, worst-patch DISTS, and conservative AdaFace
   result as supporting evidence or tie-breakers where available.
4. If no candidate passes, make no automatic recommendation. Keep every image
   available for manual inspection.

The worker returns measurements only. It never copies metadata, overwrites an
input, or chooses the output file. The Swift host owns gating, ranking, user
confirmation, and metadata transfer.

## 7. Reporting change and model comparisons

For an individual image, show the three indices alongside raw diagnostics and
the gate status:

```text
Looks index       TOPIQ-NR display index
How Close index  LPIPS / face-preservation display index
Overall index    harmonic 40/60 combination
Gate             pass, fail, or review warning with the reason
```

Do not describe an index as a percentage of the original or as proof that a
face is the same person. The user should be able to inspect the images at high
zoom even while analysis or setup continues.

Across a test set, report:

1. Fidelity pass rate, separately for portraits, group photos, and non-face
   images.
2. Median Overall among candidates that pass.
3. Median worst-patch DISTS for Full runs.
4. Median LPIPS closeness and conservative AdaFace for applicable images.
5. Pairwise win rate and the rate of face-count/match failures.

Aggregate averages alone can hide a model that changes one person in ten or
hallucinates a small but important region.

## 8. Minimal implementation and calibration

The smallest useful implementation is the Essential pack:

```text
1. Normalize and lightly align both images.
2. Re-degrade every candidate with the fixed operation.
3. Run LPIPS-AlexNet for How Close.
4. Run TOPIQ-NR for Looks.
5. Gate first, then rank passing candidates by harmonic Overall.
```

Balanced is the recommended upgrade for face-containing images because it
adds all-face, count-aware AdaFace evidence without the Full pack's deep audit.
Full is valuable for investigating ambiguous cases, but it is intentionally
not the default latency or download footprint.

There are no universal trustworthy thresholds. Calibrate the display mapping,
face thresholds, and tier gates using a blinded human evaluation set of at
least 100-200 representative images. Report calibration uncertainty and pass
rate separately from quality among passed images. The final gold standard is
human faithfulness judgment, not a single metric or an aggregate score.

FID should not participate in the pairwise decision.
