#!/usr/bin/env python3
"""Research-grade image comparison worker for Grain.

The Swift app calls this process with a JSON request file. Imports are deliberately
lazy so `--check` and the lightweight tests do not load multi-gigabyte models.
"""

from __future__ import annotations

import argparse
import fcntl
import hashlib
import io
import json
import math
import os
import socket
import sys
import threading
import time
from contextlib import contextmanager
from pathlib import Path
from typing import Any
from urllib.parse import urlparse
from urllib.request import Request, urlopen


TIERS = ("essential", "balanced", "full")
DEFAULT_TIER = "full"
QUALITY_METRICS = ("topiq", "musiq", "clipiqa")
# A deliberately provisional fast-tier gate. The display indices are not yet
# human-calibrated; keep this value explicit so calibration can replace it
# without changing the score contract.
FAST_CLOSE_GATE = 55.0


def normalize_tier(value: Any = None) -> str:
    """Return a supported analysis tier, defaulting to the full pipeline."""
    tier = DEFAULT_TIER if value is None else str(value).strip().lower()
    if tier not in TIERS:
        raise ValueError(f"Unsupported analysis tier {tier!r}; expected one of {', '.join(TIERS)}")
    return tier


def request_tier(request: dict[str, Any]) -> str:
    """Read the new tier field while accepting an early analysis_tier spelling."""
    return normalize_tier(request.get("tier", request.get("analysis_tier")))


def required_modules(tier: str) -> tuple[str, ...]:
    """Return imports needed for a tier's actual metric set."""
    normalized = normalize_tier(tier)
    modules = ["torch", "pyiqa", "cv2"]
    if normalized == "full":
        modules.append("dreamsim")
    if normalized == "full":
        modules.append("id_sim")
    return tuple(modules)


def quality_metrics_for_tier(tier: str) -> tuple[str, ...]:
    """Return the quality metrics that contribute to a tier's ranking."""
    return ("topiq", "lpips") if normalize_tier(tier) != "full" else (
        "topiq",
        "lpips",
        *QUALITY_METRICS[1:],
    )


def _bounded_index(value: Any) -> float | None:
    """Return a finite 0...100 index, or None when a model did not score."""
    try:
        number = float(value)
    except (TypeError, ValueError):
        return None
    if not math.isfinite(number):
        return None
    return min(100.0, max(0.0, number))


def weighted_harmonic(
    first: float,
    second: float,
    first_weight: float = 0.40,
    second_weight: float = 0.60,
    eps: float = 1e-6,
) -> float:
    """Combine two 0...100 indices while strongly penalizing imbalance."""
    first_index = _bounded_index(first)
    second_index = _bounded_index(second)
    if first_index is None or second_index is None:
        raise ValueError("weighted_harmonic requires finite numeric indices")
    if first_index <= 0 or second_index <= 0:
        return 0.0
    total_weight = float(first_weight) + float(second_weight)
    if total_weight <= 0 or not math.isfinite(total_weight):
        raise ValueError("harmonic weights must have a positive finite total")
    numerator = total_weight
    denominator = (float(first_weight) / max(first_index, eps)) + (
        float(second_weight) / max(second_index, eps)
    )
    return min(100.0, max(0.0, numerator / denominator))


def looks_index(topiq_raw: float | None) -> float | None:
    """Map the current uncalibrated TOPIQ-NR output to a monotonic index."""
    if topiq_raw is None:
        return None
    return _bounded_index(float(topiq_raw) * 100.0)


def perceptual_close_index(lpips_raw: float | None) -> float | None:
    """Map lower-is-better LPIPS-AlexNet distance to a monotonic index.

    This linear mapping is intentionally called an index until a human-rated
    calibration set replaces it with an isotonic calibrator.
    """
    if lpips_raw is None:
        return None
    try:
        distance = float(lpips_raw)
    except (TypeError, ValueError):
        return None
    if not math.isfinite(distance):
        return None
    return _bounded_index((1.0 - distance) * 100.0)


def identity_close_index(adaface_raw: float | None) -> float | None:
    """Map AdaFace cosine similarity to a monotonic 0...100 index."""
    if adaface_raw is None:
        return None
    try:
        similarity = float(adaface_raw)
    except (TypeError, ValueError):
        return None
    if not math.isfinite(similarity):
        return None
    # AdaFace emits cosine-like similarities. Keep negative similarities at 0
    # rather than presenting them as a meaningful negative percentage.
    return _bounded_index(similarity * 100.0)


def score_indices(
    *,
    topiq_raw: float | None,
    lpips_raw: float | None,
    identity_raw: float | None = None,
) -> dict[str, float | None]:
    """Return the user-facing Looks, Close, and Overall indices.

    How Close is LPIPS alone unless a reliable AdaFace score is present. When
    identity is available, it contributes 60% of the close harmonic mean. The
    final Overall score gives Looks 40% and Close 60%.
    """
    looks = looks_index(topiq_raw)
    perceptual = perceptual_close_index(lpips_raw)
    identity = identity_close_index(identity_raw)
    if perceptual is None:
        close = None
    elif identity is None:
        close = perceptual
    else:
        close = weighted_harmonic(perceptual, identity)
    overall = weighted_harmonic(looks, close) if looks is not None and close is not None else None
    return {
        "looks_index": looks,
        "perceptual_close_index": perceptual,
        "identity_close_index": identity,
        "close_index": close,
        "overall_index": overall,
    }


def configure_model_caches(model_root: Path) -> Path:
    """Keep Torch, Hugging Face, and metric caches inside the selected model root."""
    root = model_root.expanduser().resolve()
    root.mkdir(parents=True, exist_ok=True)
    cache_paths = {
        "GRAIN_MODEL_ROOT": root,
        "TORCH_HOME": root / "torch",
        "XDG_CACHE_HOME": root / "xdg-cache",
        "HF_HOME": root / "huggingface",
        "HUGGINGFACE_HUB_CACHE": root / "huggingface" / "hub",
        # Some versions of transformers still read this legacy variable.
        "TRANSFORMERS_CACHE": root / "huggingface" / "transformers",
    }
    # timm otherwise prefers a hidden Hugging Face fetch while TOPIQ loads.
    # Grain owns the fallback checkpoint download so it can resume and report bytes.
    os.environ["TIMM_USE_OLD_CACHE"] = "1"
    for name, path in cache_paths.items():
        os.environ[name] = str(path)
        if name != "GRAIN_MODEL_ROOT":
            path.mkdir(parents=True, exist_ok=True)
    return root


def cleanup_extracted_dreamsim_archives(model_root: Path) -> None:
    """Delete only fully extracted DreamSim archives in the model cache."""
    import zipfile

    root = model_root.expanduser().resolve()
    for archive in root.rglob("pretrained.zip"):
        if not archive.is_file():
            continue
        try:
            with zipfile.ZipFile(archive) as bundle:
                files = [info for info in bundle.infolist() if not info.is_dir()]
                parent = archive.parent.resolve()
                extracted = all(
                    (parent / info.filename).resolve().is_relative_to(parent)
                    and (parent / info.filename).is_file()
                    for info in files
                )
            if files and extracted:
                archive.unlink()
        except (OSError, ValueError, zipfile.BadZipFile):
            # A partial or unrelated archive is safer left for the next run.
            continue


def emit_progress(fraction: float, message: str, stream=None) -> None:
    """Emit one machine-readable progress line without disturbing JSON output."""
    target = sys.stdout if stream is None else stream
    bounded = min(1.0, max(0.0, float(fraction)))
    rendered_fraction = f"{bounded:.6f}".rstrip("0").rstrip(".") or "0"
    safe_message = " ".join(str(message).replace("\t", " ").splitlines()).strip()
    target.write(f"GRAIN_PROGRESS\t{rendered_fraction}\t{safe_message}\n")
    target.flush()


def _format_bytes(count: int) -> str:
    if count < 1024:
        return f"{count} B"
    if count < 1024 * 1024:
        return f"{count / 1024:.0f} KB"
    return f"{count / (1024 * 1024):.0f} MB"


def _matches_hash(path: Path, prefix: str) -> bool:
    digest = hashlib.sha256()
    with path.open("rb") as downloaded_file:
        for chunk in iter(lambda: downloaded_file.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest().startswith(prefix)


def ensure_cached_download(
    url: str,
    target: Path,
    label: str,
    start_fraction: float,
    end_fraction: float,
    *,
    hash_prefix: str | None = None,
    progress=emit_progress,
) -> Path:
    """Serialize a resumable model download across every Grain worker."""
    resolved_target = target.expanduser().resolve()
    resolved_target.parent.mkdir(parents=True, exist_ok=True)
    lock_path = resolved_target.with_name(f"{resolved_target.name}.lock")
    with lock_path.open("a+b") as lock:
        try:
            fcntl.flock(lock.fileno(), fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            progress(start_fraction, f"Waiting for the existing {label} download")
            fcntl.flock(lock.fileno(), fcntl.LOCK_EX)
        return _ensure_cached_download_locked(
            url,
            resolved_target,
            label,
            start_fraction,
            end_fraction,
            hash_prefix=hash_prefix,
            progress=progress,
        )


def _ensure_cached_download_locked(
    url: str,
    target: Path,
    label: str,
    start_fraction: float,
    end_fraction: float,
    *,
    hash_prefix: str | None,
    progress,
) -> Path:
    """Download a model to a stable partial while the per-model lock is held."""
    target = target.expanduser().resolve()
    target.parent.mkdir(parents=True, exist_ok=True)
    partial = target.with_name(f"{target.name}.partial")
    legacy_partials = list(target.parent.glob(f"{target.name}.*.partial"))

    if target.is_file():
        if hash_prefix:
            progress(
                start_fraction,
                f"Verifying cached {label} ({_format_bytes(target.stat().st_size)})",
            )
        if hash_prefix and not _matches_hash(target, hash_prefix):
            if not partial.is_file() or target.stat().st_size > partial.stat().st_size:
                partial.unlink(missing_ok=True)
                target.replace(partial)
            else:
                target.unlink()
            progress(start_fraction, f"Repairing the cached {label}")
        else:
            for stale in legacy_partials + ([partial] if partial.is_file() else []):
                stale.unlink(missing_ok=True)
            progress(end_fraction, f"{label} ready")
            return target

    candidates = [path for path in [partial, *legacy_partials] if path.is_file()]
    if candidates:
        largest = max(candidates, key=lambda path: path.stat().st_size)
        if largest != partial:
            partial.unlink(missing_ok=True)
            largest.replace(partial)
        for stale in candidates:
            if stale != largest and stale != partial:
                stale.unlink(missing_ok=True)

    downloaded = partial.stat().st_size if partial.is_file() else 0
    headers = {"User-Agent": "Grain/0.1"}
    if downloaded:
        headers["Range"] = f"bytes={downloaded}-"
    request = Request(url, headers=headers)
    last_update = 0.0

    with urlopen(request, timeout=30) as response:
        status = getattr(response, "status", 200)
        if downloaded and status != 206:
            downloaded = 0
        content_length = int(response.headers.get("Content-Length", "0") or 0)
        total = downloaded + content_length if status == 206 else content_length
        mode = "ab" if downloaded and status == 206 else "wb"
        with partial.open(mode) as output:
            while chunk := response.read(1024 * 1024):
                output.write(chunk)
                downloaded += len(chunk)
                now = time.monotonic()
                if now - last_update >= 0.15:
                    ratio = downloaded / total if total else 0
                    fraction = start_fraction + (end_fraction - start_fraction) * min(1, ratio)
                    total_text = f" of {_format_bytes(total)}" if total else ""
                    progress(
                        fraction,
                        f"Downloading {label}: {_format_bytes(downloaded)}{total_text}",
                    )
                    last_update = now

    if hash_prefix:
        if not _matches_hash(partial, hash_prefix):
            partial.unlink(missing_ok=True)
            raise RuntimeError(f"Downloaded {label} failed its integrity check")

    partial.replace(target)
    progress(end_fraction, f"{label} ready ({_format_bytes(downloaded)})")
    return target


@contextmanager
def model_loading_progress(fraction: float, label: str):
    """Keep an upstream model loader visibly alive without inventing byte progress."""
    stopped = threading.Event()
    started = time.monotonic()
    emit_progress(fraction, label)

    def heartbeat() -> None:
        while not stopped.wait(5):
            elapsed = max(1, round(time.monotonic() - started))
            emit_progress(fraction, f"{label} ({elapsed}s elapsed)")

    thread = threading.Thread(target=heartbeat, name="grain-model-progress", daemon=True)
    thread.start()
    try:
        yield
    finally:
        stopped.set()
        thread.join(timeout=0.2)


def percentile_ranks(values: list[float]) -> list[float]:
    """Return average-tie percentile ranks on a 0...100 scale."""
    if not values:
        return []
    if len(values) == 1:
        return [50.0]
    result: list[float] = []
    for value in values:
        lower = sum(other < value for other in values)
        equal = sum(other == value for other in values)
        average_index = lower + (equal - 1) / 2
        result.append(100 * average_index / (len(values) - 1))
    return result


def validate_alignment(matrix: Any, width: int, height: int) -> bool:
    """Permit only small translation, rotation, and scale changes."""
    a, b, tx = (float(value) for value in matrix[0])
    c, d, ty = (float(value) for value in matrix[1])
    scale_x = math.sqrt(a * a + c * c)
    scale_y = math.sqrt(b * b + d * d)
    rotation = abs(math.degrees(math.atan2(c, a)))
    dot = a * b + c * d
    determinant = a * d - b * c
    return (
        0.98 <= scale_x <= 1.02
        and 0.98 <= scale_y <= 1.02
        and abs(scale_x - scale_y) <= 0.005
        and abs(dot) <= 0.002
        and determinant > 0
        and rotation <= 2.0
        and abs(tx) <= width * 0.02
        and abs(ty) <= height * 0.02
    )


def _load_rgb(path: str):
    from PIL import Image, ImageCms, ImageOps

    image = ImageOps.exif_transpose(Image.open(path))
    profile = image.info.get("icc_profile")
    if profile:
        try:
            image = ImageCms.profileToProfile(
                image,
                ImageCms.ImageCmsProfile(io.BytesIO(profile)),
                ImageCms.createProfile("sRGB"),
                outputMode="RGB",
            )
        except (ImageCms.PyCMSError, OSError):
            image = image.convert("RGB")
    return image.convert("RGB")


def _fixed_redegrade(image):
    """Apply the same deterministic degradation to every aligned candidate."""
    from PIL import Image, ImageFilter

    # A mild blur and high-quality JPEG round-trip approximate the information
    # bottleneck of a restored source without optimizing a degradation per
    # candidate. This is deliberately fixed for every tier and image.
    softened = image.filter(ImageFilter.GaussianBlur(radius=0.6))
    buffer = io.BytesIO()
    softened.save(buffer, format="JPEG", quality=95, subsampling=0, optimize=False)
    buffer.seek(0)
    with Image.open(buffer) as round_tripped:
        return round_tripped.convert("RGB").copy()


def _align_and_redegrade(original, candidate):
    import cv2
    import numpy as np
    from PIL import Image, ImageOps

    aspect_delta = abs(original.width / original.height - candidate.width / candidate.height)
    aspect_matches = aspect_delta < 0.01
    if aspect_matches:
        resized = candidate.resize(original.size, Image.Resampling.LANCZOS)
    else:
        # Keep geometry intact for diagnostics. This candidate is marked
        # ineligible and cannot pass the fidelity gate.
        contained = ImageOps.contain(candidate, original.size, Image.Resampling.LANCZOS)
        resized = Image.new("RGB", original.size)
        resized.paste(
            contained,
            ((original.width - contained.width) // 2, (original.height - contained.height) // 2),
        )
    if not aspect_matches:
        return _fixed_redegrade(resized), False, False

    reference = cv2.cvtColor(np.asarray(original), cv2.COLOR_RGB2GRAY).astype("float32") / 255
    moving = cv2.cvtColor(np.asarray(resized), cv2.COLOR_RGB2GRAY).astype("float32") / 255
    matrix = np.eye(2, 3, dtype="float32")
    criteria = (cv2.TERM_CRITERIA_EPS | cv2.TERM_CRITERIA_COUNT, 80, 1e-6)
    try:
        cv2.findTransformECC(reference, moving, matrix, cv2.MOTION_AFFINE, criteria)
        if not validate_alignment(matrix, original.width, original.height):
            return _fixed_redegrade(resized), aspect_matches, False
        aligned = cv2.warpAffine(
            np.asarray(resized),
            matrix,
            original.size,
            flags=cv2.INTER_LANCZOS4 | cv2.WARP_INVERSE_MAP,
            borderMode=cv2.BORDER_REFLECT,
        )
        return _fixed_redegrade(Image.fromarray(aligned)), aspect_matches, True
    except cv2.error:
        return _fixed_redegrade(resized), aspect_matches, False


def _tensor(image, device):
    import numpy as np
    import torch

    array = np.asarray(image).astype("float32") / 255
    return torch.from_numpy(array).permute(2, 0, 1).unsqueeze(0).to(device)


def _analysis_view(original, candidate, max_side: int = 896):
    from PIL import Image

    # Remove the small border potentially introduced by rigid alignment. The
    # same crop is applied to both sides and still preserves the image view.
    border_x = round(original.width * 0.021)
    border_y = round(original.height * 0.021)
    if original.width - 2 * border_x >= 64 and original.height - 2 * border_y >= 64:
        box = (border_x, border_y, original.width - border_x, original.height - border_y)
        original = original.crop(box)
        candidate = candidate.crop(box)
    scale = min(1.0, max_side / max(original.size))
    size = (max(1, round(original.width * scale)), max(1, round(original.height * scale)))
    return (
        original.resize(size, Image.Resampling.LANCZOS),
        candidate.resize(size, Image.Resampling.LANCZOS),
    )


def _patch_pairs(original, candidate, patch_size: int = 224, stride: int = 112):
    width, height = original.size
    if width < patch_size or height < patch_size:
        from PIL import Image

        scale = max(patch_size / width, patch_size / height)
        size = (math.ceil(width * scale), math.ceil(height * scale))
        original = original.resize(size, Image.Resampling.LANCZOS)
        candidate = candidate.resize(size, Image.Resampling.LANCZOS)
        width, height = size

    xs = list(range(0, max(1, width - patch_size + 1), stride))
    ys = list(range(0, max(1, height - patch_size + 1), stride))
    if xs[-1] != width - patch_size:
        xs.append(width - patch_size)
    if ys[-1] != height - patch_size:
        ys.append(height - patch_size)
    return [
        (
            original.crop((x, y, x + patch_size, y + patch_size)),
            candidate.crop((x, y, x + patch_size, y + patch_size)),
            {"x": x / width, "y": y / height, "width": patch_size / width, "height": patch_size / height},
        )
        for y in ys
        for x in xs
    ]


class Models:
    def __init__(self, model_root: Path, tier: str):
        model_root = configure_model_caches(model_root)
        import pyiqa
        import torch

        self.torch = torch
        self.tier = normalize_tier(tier)
        # CPU is slower but consistently supported by every metric on macOS.
        self.device = torch.device("cpu")
        socket.setdefaulttimeout(30)
        torch.set_num_threads(max(1, min(8, os.cpu_count() or 1)))
        self.model_root = model_root
        self.dists = None
        self.lpips = None
        self.musiq = None
        self.clipiqa = None
        self.dreamsim = None
        self.dream_preprocess = None

        # DISTS pulls a 500+ MB VGG16 backbone and is reserved for Full. The
        # fast tiers should not pay that startup cost or run its patch loop.
        if self.tier == "full":
            from pyiqa.archs.dists_arch import default_model_urls
            from torchvision.models import VGG16_Weights

            torch_hub = Path(torch.hub.get_dir())
            vgg_url = VGG16_Weights.IMAGENET1K_V1.url
            ensure_cached_download(
                vgg_url,
                torch_hub / "checkpoints" / Path(urlparse(vgg_url).path).name,
                "DISTS backbone",
                0.02,
                0.24,
                hash_prefix="397923af",
            )
            dists_url = default_model_urls["url"]
            ensure_cached_download(
                dists_url,
                torch_hub / "pyiqa" / Path(urlparse(dists_url).path).name,
                "DISTS metric weights",
                0.24,
                0.28,
                hash_prefix="f5e65c96",
            )
            with model_loading_progress(0.29, "Loading DISTS fidelity model"):
                self.dists = pyiqa.create_metric("dists", device=self.device)

        from pyiqa.archs.topiq_arch import default_model_urls as topiq_model_urls
        from pyiqa.archs.lpips_arch import default_model_urls as lpips_model_urls
        from torchvision.models import AlexNet_Weights

        torch_hub = Path(torch.hub.get_dir())
        topiq_backbone_url = (
            "https://github.com/rwightman/pytorch-image-models/releases/download/"
            "v0.1-rsb-weights/resnet50_a1_0-14fe96d1.pth"
        )
        topiq_url = topiq_model_urls["cfanet_nr_koniq_res50"]
        tier_start = 0.30 if self.tier == "full" else 0.02
        tier_backbone_end = 0.37 if self.tier == "full" else 0.14
        tier_topiq_end = 0.41 if self.tier == "full" else 0.20
        ensure_cached_download(
            topiq_backbone_url,
            torch_hub / "checkpoints" / Path(urlparse(topiq_backbone_url).path).name,
            "TOPIQ ResNet-50 backbone",
            tier_start,
            tier_backbone_end,
            hash_prefix="14fe96d1",
        )
        ensure_cached_download(
            topiq_url,
            torch_hub / "pyiqa" / Path(urlparse(topiq_url).path).name,
            "TOPIQ metric weights",
            tier_backbone_end,
            tier_topiq_end,
            hash_prefix="9a73138b",
        )
        with model_loading_progress(tier_topiq_end + 0.01, "Loading TOPIQ quality model"):
            self.topiq = pyiqa.create_metric("topiq_nr", device=self.device)

        # LPIPS-AlexNet has a torchvision backbone plus a small pyiqa head.
        # Download both into the exact cache paths their loaders use so the
        # first interactive run reports byte progress rather than hiding in
        # torch.hub.
        alex_url = AlexNet_Weights.IMAGENET1K_V1.url
        alex_start = 0.42 if self.tier == "full" else 0.22
        alex_end = 0.62 if self.tier == "full" else 0.43
        ensure_cached_download(
            alex_url,
            torch_hub / "checkpoints" / Path(urlparse(alex_url).path).name,
            "LPIPS AlexNet backbone",
            alex_start,
            alex_end,
            hash_prefix="7be5be79",
        )
        lpips_url = lpips_model_urls["0.1_alex"]
        head_start = alex_end + 0.01
        head_end = head_start + 0.02
        ensure_cached_download(
            lpips_url,
            torch_hub / "pyiqa" / Path(urlparse(lpips_url).path).name,
            "LPIPS AlexNet head",
            head_start,
            head_end,
            hash_prefix="df73285e",
        )
        with model_loading_progress(head_end + 0.01, "Loading LPIPS closeness model"):
            self.lpips = pyiqa.create_metric("lpips", device=self.device)

        if self.tier == "full":
            from dreamsim import dreamsim

            with model_loading_progress(0.69, "Loading MUSIQ quality model"):
                self.musiq = pyiqa.create_metric("musiq", device=self.device)
            with model_loading_progress(0.72, "Loading CLIP-IQA quality model"):
                self.clipiqa = pyiqa.create_metric("clipiqa+", device=self.device)
            with model_loading_progress(0.75, "Loading ensemble DreamSim"):
                self.dreamsim, self.dream_preprocess = dreamsim(
                    pretrained=True,
                    dreamsim_type="ensemble",
                    device=str(self.device),
                    cache_dir=str(model_root / "dreamsim"),
                )
            cleanup_extracted_dreamsim_archives(model_root)

        self._idsim = None
        self._adaface = None
        self._face_detector = None
        self._adaface_checked = False
        self._adaface_status = "not_in_pack" if self.tier == "essential" else "model_unavailable"

    def idsim(self):
        if self._idsim is None:
            from id_sim import id_sim

            self._idsim = id_sim(
                pretrained=True,
                id_sim_type="dinov2_vitb14_cls_patch",
                device=str(self.device),
                cache_dir=str(self.model_root / "id_sim"),
            )
        return self._idsim

    def adaface(self):
        if self.tier == "essential":
            return None, None
        if self._adaface is not None:
            return self._adaface, self._face_detector
        if self._adaface_checked:
            return None, None

        import importlib
        import torch

        root = Path(os.environ.get("GRAIN_ADAFACE_ROOT", self.model_root.parent / "AdaFace"))
        checkpoint = root / "pretrained" / "adaface_ir50_ms1mv2.ckpt"
        if not checkpoint.exists():
            self._adaface_checked = True
            return None, None
        sys.path.insert(0, str(root))
        try:
            net = importlib.import_module("net")
            mtcnn = importlib.import_module("face_alignment.mtcnn")
            model = net.build_model("ir_50")
            state = torch.load(checkpoint, map_location="cpu", weights_only=False)["state_dict"]
            model.load_state_dict({key[6:]: value for key, value in state.items() if key.startswith("model.")})
            model.eval()
            self._adaface = model
            self._face_detector = mtcnn.MTCNN(device="cpu", crop_size=(112, 112))
            self._adaface_status = "available"
            return self._adaface, self._face_detector
        except (ImportError, ModuleNotFoundError, OSError, RuntimeError, ValueError, KeyError):
            self._adaface_checked = True
            self._adaface_status = "failed"
            return None, None


def _greedy_face_pairs(original_centers, candidate_centers):
    """Match faces by normalized position without allowing a face to be reused."""
    distances = sorted(
        (
            (math.dist(original_center, candidate_center), original_index, candidate_index)
            for original_index, original_center in enumerate(original_centers)
            for candidate_index, candidate_center in enumerate(candidate_centers)
        ),
        key=lambda item: item[0],
    )
    pairs = []
    used_originals = set()
    used_candidates = set()
    for _, original_index, candidate_index in distances:
        if original_index in used_originals or candidate_index in used_candidates:
            continue
        pairs.append((original_index, candidate_index))
        used_originals.add(original_index)
        used_candidates.add(candidate_index)
        if len(pairs) == min(len(original_centers), len(candidate_centers)):
            break
    return pairs


def _normalized_face_centers(boxes, image):
    return [
        (
            (float(box[0]) + float(box[2])) / (2 * image.width),
            (float(box[1]) + float(box[3])) / (2 * image.height),
        )
        for box in boxes
    ]


def _adaface_similarity(models: Models, original, candidate):
    import numpy as np
    import torch

    model, detector = models.adaface()
    if model is None or detector is None:
        # A missing pack is not equivalent to "no faces". Use a sentinel
        # mismatch so callers cannot accidentally pass a face gate with 0 == 0.
        status = getattr(models, "_adaface_status", "model_unavailable")
        if status == "not_in_pack":
            return None, False, None, None, None, False, status
        return None, False, -1, -1, 0, True, status
    face_check_performed = True
    try:
        original_boxes, original_faces = detector.align_multi(original, limit=None)
        candidate_boxes, candidate_faces = detector.align_multi(candidate, limit=None)
        original_count = len(original_faces or [])
        candidate_count = len(candidate_faces or [])
        if not original_faces:
            return None, False, original_count, candidate_count, 0, face_check_performed, "no_faces"
        if not candidate_faces:
            return None, True, original_count, candidate_count, 0, face_check_performed, "count_mismatch"

        def face_tensor(image):
            array = ((np.asarray(image)[:, :, ::-1] / 255.0) - 0.5) / 0.5
            return torch.tensor(array.transpose(2, 0, 1).copy()).float().unsqueeze(0)

        pairs = _greedy_face_pairs(
            _normalized_face_centers(original_boxes, original),
            _normalized_face_centers(candidate_boxes, candidate),
        )
        if not pairs:
            return None, True, original_count, candidate_count, 0, face_check_performed, "count_mismatch"
        similarities = []
        with torch.inference_mode():
            for original_index, candidate_index in pairs:
                original_feature, _ = model(face_tensor(original_faces[original_index]))
                candidate_feature, _ = model(face_tensor(candidate_faces[candidate_index]))
                similarities.append(float((original_feature @ candidate_feature.T).squeeze()))
        status = "scored" if len(pairs) == original_count == candidate_count else "count_mismatch"
        return min(similarities), True, original_count, candidate_count, len(pairs), face_check_performed, status
    except (IndexError, TypeError, ValueError, RuntimeError, OSError):
        return None, False, -1, -1, 0, face_check_performed, "failed"


def _quality_view(image, max_side: int = 2048):
    from PIL import Image

    if max(image.size) <= max_side:
        return image
    scale = max_side / max(image.size)
    size = (max(1, round(image.width * scale)), max(1, round(image.height * scale)))
    return image.resize(size, Image.Resampling.LANCZOS)


def _safe_metric_score(metric, image_tensor):
    """Return a scalar metric value, or null when an optional metric is unavailable."""
    if metric is None:
        return None
    try:
        value = float(metric(image_tensor).squeeze().cpu())
        return value if math.isfinite(value) else None
    except (AttributeError, IndexError, TypeError, ValueError, RuntimeError, OSError):
        return None


def _safe_pair_metric(metric, candidate_tensor, reference_tensor):
    """Return a scalar full-reference metric value, or null on model failure."""
    if metric is None:
        return None
    try:
        value = float(metric(candidate_tensor, reference_tensor).squeeze().cpu())
        return value if math.isfinite(value) else None
    except (AttributeError, IndexError, TypeError, ValueError, RuntimeError, OSError):
        return None


def _lpips_view(original, candidate):
    """Build the small aligned view used by LPIPS, including its size floor."""
    from PIL import Image

    view_original, view_candidate = _analysis_view(original, candidate, max_side=256)
    minimum = min(view_original.size)
    if minimum < 64:
        scale = 64 / max(1, minimum)
        size = (
            max(64, round(view_original.width * scale)),
            max(64, round(view_original.height * scale)),
        )
        view_original = view_original.resize(size, Image.Resampling.LANCZOS)
        view_candidate = view_candidate.resize(size, Image.Resampling.LANCZOS)
    return view_original, view_candidate


def _fidelity_diagnostic(
    *,
    tier: str,
    aspect_matches: bool,
    roundtrip_dists: float | None,
    worst_patch_dists: float | None,
    face_check_status: str,
    close_index: float | None,
    overall_index: float | None,
) -> tuple[bool, str | None]:
    """Return a conservative machine-readable fidelity outcome.

    Fast tiers intentionally do not pretend LPIPS is a calibrated absolute
    fidelity gate. They still fail known geometry/face failures. Full keeps the
    existing DISTS thresholds for the deep audit.
    """
    if not aspect_matches:
        return False, "aspect_mismatch"
    if face_check_status in {"count_mismatch", "failed", "model_unavailable"}:
        return False, {
            "count_mismatch": "face_count_mismatch",
            "failed": "face_check_failed",
            "model_unavailable": "face_model_unavailable",
        }[face_check_status]
    if tier == "full":
        if roundtrip_dists is None or worst_patch_dists is None:
            return False, "deep_audit_unavailable"
        if roundtrip_dists > 0.20 or worst_patch_dists > 0.34:
            return False, "content_drift"
    # LPIPS is exposed as an index for comparison and ranking, not as a
    # calibrated pass/fail threshold. A missing score is an explicit warning.
    if close_index is None or overall_index is None:
        return False, "close_score_unavailable"
    if tier != "full" and close_index < FAST_CLOSE_GATE:
        return False, "content_drift"
    return True, None


def analyze(request: dict[str, Any]) -> dict[str, Any]:
    tier = request_tier(request)
    emit_progress(0.0, "starting")
    model_root = configure_model_caches(Path(request["model_root"]))
    emit_progress(0.01, f"loading {tier} pack")
    import torch

    models = Models(model_root, tier)
    model_ready_fraction = 0.78 if tier == "full" else 0.50
    emit_progress(model_ready_fraction, "models ready")
    original = _load_rgb(request["original"])
    subject_mode = request.get("subject_mode", "none")
    requested_candidates = request.get("candidates", [])
    candidates: list[dict[str, Any]] = []
    total = len(requested_candidates)
    candidate_start_fraction = model_ready_fraction + 0.02
    candidate_end_fraction = 0.96

    id_model = None
    id_preprocess = None
    if tier == "full" and subject_mode == "identifiable":
        try:
            id_model, id_preprocess = models.idsim()
        except (ImportError, ModuleNotFoundError, OSError, RuntimeError, TypeError, ValueError):
            id_model = None
            id_preprocess = None

    with torch.inference_mode():
        for index, item in enumerate(requested_candidates):
            start_fraction = candidate_start_fraction + (
                candidate_end_fraction - candidate_start_fraction
            ) * index / max(1, total)
            end_fraction = candidate_start_fraction + (
                candidate_end_fraction - candidate_start_fraction
            ) * (index + 1) / max(1, total)
            emit_progress(start_fraction, f"candidate {index + 1}/{total}: starting")
            candidate = _load_rgb(item["path"])
            degraded, aspect_matches, aligned = _align_and_redegrade(original, candidate)
            lpips_original, lpips_candidate = _lpips_view(original, degraded)
            lpips_original_tensor = _tensor(lpips_original, models.device)
            lpips_candidate_tensor = _tensor(lpips_candidate, models.device)
            lpips_raw = _safe_pair_metric(
                models.lpips,
                lpips_candidate_tensor,
                lpips_original_tensor,
            )

            roundtrip = None
            worst_value = None
            worst_region = None
            view_original = lpips_original
            view_candidate = lpips_candidate
            if tier == "full":
                view_original, view_candidate = _analysis_view(original, degraded)
                original_tensor = _tensor(view_original, models.device)
                candidate_tensor = _tensor(view_candidate, models.device)
                roundtrip = _safe_pair_metric(models.dists, candidate_tensor, original_tensor)

                patch_pairs = _patch_pairs(view_original, view_candidate)
                patch_originals = models.torch.cat(
                    [_tensor(pair[0], models.device) for pair in patch_pairs]
                )
                patch_candidates = models.torch.cat(
                    [_tensor(pair[1], models.device) for pair in patch_pairs]
                )
                patch_scores = models.dists(patch_candidates, patch_originals).flatten().cpu().tolist()
                patch_values = [
                    (float(value), pair[2])
                    for value, pair in zip(patch_scores, patch_pairs, strict=True)
                    if math.isfinite(float(value))
                ]
                if patch_values:
                    patch_values.sort(key=lambda pair: pair[0])
                    patch_index = min(
                        len(patch_values) - 1,
                        max(0, math.ceil(len(patch_values) * 0.95) - 1),
                    )
                    worst_value, worst_region = patch_values[patch_index]
            span = end_fraction - start_fraction
            if tier == "full":
                emit_progress(start_fraction + span * 0.40, f"candidate {index + 1}/{total}: DISTS audit complete")
            else:
                emit_progress(start_fraction + span * 0.35, f"candidate {index + 1}/{total}: LPIPS closeness complete")

            dreamsim_score = None
            if models.dreamsim is not None and models.dream_preprocess is not None:
                try:
                    dream_original = models.dream_preprocess(view_original).to(models.device)
                    dream_candidate = models.dream_preprocess(view_candidate).to(models.device)
                    dreamsim_score = float(
                        models.dreamsim(dream_original, dream_candidate).squeeze().cpu()
                    )
                except (AttributeError, IndexError, TypeError, ValueError, RuntimeError, OSError):
                    dreamsim_score = None
            if models.dreamsim is not None:
                emit_progress(
                    start_fraction + span * 0.56,
                    f"candidate {index + 1}/{total}: DreamSim complete",
                )

            id_distance = None
            if id_model is not None and id_preprocess is not None:
                try:
                    id_original = id_preprocess(original).to(models.device)
                    id_candidate = id_preprocess(candidate).to(models.device)
                    id_distance = float(
                        id_model(id_original, id_candidate, mode="joint").squeeze().cpu()
                    )
                except (AttributeError, IndexError, TypeError, ValueError, RuntimeError, OSError):
                    id_distance = None

            if tier != "essential":
                (
                    adaface,
                    face_detected,
                    original_faces,
                    candidate_faces,
                    faces_matched,
                    face_check_performed,
                    face_check_status,
                ) = _adaface_similarity(models, original, candidate)
            else:
                adaface = None
                face_detected = False
                original_faces = None
                candidate_faces = None
                faces_matched = None
                face_check_performed = False
                face_check_status = "not_in_pack"

            quality_side = 2048 if tier == "full" else 1024
            candidate_full = _tensor(_quality_view(candidate, max_side=quality_side), models.device)
            topiq_raw = _safe_metric_score(models.topiq, candidate_full)
            scores = score_indices(
                topiq_raw=topiq_raw,
                lpips_raw=lpips_raw,
                # A partial group match is useful as a diagnostic, but it is
                # not reliable enough to lower/raise the user-facing Close
                # score. Only an exact all-face match contributes identity.
                identity_raw=adaface if face_check_status == "scored" else None,
            )
            fidelity_pass, fidelity_warning = _fidelity_diagnostic(
                tier=tier,
                aspect_matches=aspect_matches,
                roundtrip_dists=roundtrip,
                worst_patch_dists=worst_value,
                face_check_status=face_check_status,
                close_index=scores["close_index"],
                overall_index=scores["overall_index"],
            )
            candidates.append(
                {
                    "id": item["id"],
                    "roundtrip_dists": roundtrip,
                    "worst_patch_dists": worst_value,
                    "worst_patch": worst_region,
                    "dreamsim": dreamsim_score,
                    "id_sim": id_distance,
                    "adaface": adaface,
                    "face_check_performed": face_check_performed,
                    "face_check_status": face_check_status,
                    "face_detected": face_detected,
                    "original_face_count": original_faces,
                    "candidate_face_count": candidate_faces,
                    "faces_matched": faces_matched,
                    "lpips": lpips_raw,
                    "looks_index": scores["looks_index"],
                    "perceptual_close_index": scores["perceptual_close_index"],
                    "identity_close_index": scores["identity_close_index"],
                    "close_index": scores["close_index"],
                    "overall_index": scores["overall_index"],
                    "fidelity_pass": fidelity_pass,
                    "fidelity_warning": fidelity_warning,
                    "topiq": topiq_raw,
                    "musiq": _safe_metric_score(models.musiq, candidate_full),
                    "clipiqa": _safe_metric_score(models.clipiqa, candidate_full),
                    "aspect_ratio_matches": aspect_matches,
                    "rigid_alignment_applied": aligned,
                }
            )
            emit_progress(end_fraction, f"candidate {index + 1}/{total}: quality scores complete")

    for key in ("lpips", *QUALITY_METRICS):
        values = [candidate[key] for candidate in candidates if candidate[key] is not None]
        # Percentile ranks are higher-is-better diagnostics. LPIPS itself is
        # lower-is-better, so invert it before ranking rather than publishing
        # a backwards quality percentile.
        rank_values = [-value for value in values] if key == "lpips" else values
        ranks = percentile_ranks(rank_values)
        rank_index = 0
        for candidate in candidates:
            if candidate[key] is None:
                candidate[f"{key}_percentile"] = None
            else:
                candidate[f"{key}_percentile"] = ranks[rank_index]
                rank_index += 1

    active_quality_metrics = quality_metrics_for_tier(tier)
    for candidate in candidates:
        available_ranks = [
            candidate[f"{key}_percentile"]
            for key in active_quality_metrics
            if candidate[f"{key}_percentile"] is not None
        ]
        candidate["quality_percentile"] = (
            sum(available_ranks) / len(available_ranks) if available_ranks else None
        )

    if tier == "full":
        cleanup_extracted_dreamsim_archives(model_root)
    emit_progress(0.97, "ranking candidates")
    emit_progress(1.0, "complete")
    active_metrics = ["topiq_nr", "lpips_alexnet"]
    if tier != "essential":
        active_metrics.append("adaface_group")
    if tier == "full":
        active_metrics.extend(["dists", "dreamsim", "musiq", "clipiqa"])
    return {
        "schema_version": 1,
        "engine": f"{tier} pack: " + ", ".join(active_metrics),
        "active_metrics": active_metrics,
        "tier": tier,
        "analysis_tier": tier,
        "candidates": candidates,
    }


def check(tier: str = DEFAULT_TIER) -> tuple[dict[str, Any], bool]:
    normalized_tier = normalize_tier(tier)
    modules = {}
    for module in (*required_modules(normalized_tier), "pytorch_lightning"):
        try:
            imported = __import__(module)
            modules[module] = getattr(imported, "__version__", "installed")
        except Exception as error:  # noqa: BLE001 - diagnostics must report every import failure
            modules[module] = f"missing: {error}"
    ready = all(not str(value).startswith("missing:") for value in modules.values())
    return {"schema_version": 1, "tier": normalized_tier, "modules": modules}, ready


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("request", nargs="?", type=Path)
    parser.add_argument("--check", action="store_true")
    parser.add_argument(
        "--tier",
        default=os.environ.get("GRAIN_ANALYSIS_TIER", DEFAULT_TIER),
        help="analysis tier used by --check (essential, balanced, or full)",
    )
    args = parser.parse_args()
    try:
        if args.check:
            output, ready = check(args.tier)
            print(json.dumps(output, allow_nan=False))
            return 0 if ready else 1
        output = analyze(json.loads(args.request.read_text()))
        print(json.dumps(output, allow_nan=False))
        return 0
    except Exception as error:  # noqa: BLE001 - errors cross a process boundary as JSON
        print(json.dumps({"error": str(error), "type": type(error).__name__}), file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
