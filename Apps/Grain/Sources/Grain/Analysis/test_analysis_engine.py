import io
import os
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).parent))

from analysis_engine import (
    _greedy_face_pairs,
    _fixed_redegrade,
    _normalized_face_centers,
    analyze,
    configure_model_caches,
    emit_progress,
    ensure_cached_download,
    score_indices,
    weighted_harmonic,
    percentile_ranks,
    quality_metrics_for_tier,
    request_tier,
    required_modules,
    validate_alignment,
)


class AnalysisHelpersTests(unittest.TestCase):
    def test_percentiles_average_ties(self):
        self.assertEqual(percentile_ranks([10, 20, 20, 40]), [0, 50, 50, 100])

    def test_single_candidate_percentile_is_neutral(self):
        self.assertEqual(percentile_ranks([10]), [50])

    def test_alignment_rejects_large_translation(self):
        self.assertFalse(validate_alignment([[1, 0, 30], [0, 1, 0]], 1000, 800))

    def test_alignment_accepts_small_rigid_change(self):
        self.assertTrue(validate_alignment([[1, 0, 4], [0, 1, -3]], 1000, 800))

    def test_alignment_rejects_shear(self):
        self.assertFalse(validate_alignment([[1, 0.01, 0], [0, 1, 0]], 1000, 800))

    def test_face_matching_uses_normalized_position_without_reuse(self):
        pairs = _greedy_face_pairs(
            [(0.2, 0.2), (0.8, 0.2), (0.2, 0.8), (0.8, 0.8)],
            [(0.79, 0.81), (0.21, 0.19), (0.79, 0.21), (0.19, 0.79), (0.5, 0.5)],
        )
        self.assertEqual(set(pairs), {(0, 1), (1, 2), (2, 3), (3, 0)})

    def test_face_centers_are_resolution_independent(self):
        class Image:
            width = 1000
            height = 500

        centers = _normalized_face_centers([[100, 50, 300, 250, 0.99]], Image())
        self.assertEqual(centers, [(0.2, 0.3)])

    def test_redegradation_is_fixed_and_preserves_geometry(self):
        from PIL import Image

        source = Image.new("RGB", (96, 64), (120, 80, 40))
        first = _fixed_redegrade(source)
        second = _fixed_redegrade(source)
        self.assertEqual(first.size, source.size)
        self.assertEqual(first.mode, "RGB")
        self.assertEqual(first.tobytes(), second.tobytes())

    def test_tiers_load_only_their_declared_metric_groups(self):
        self.assertEqual(request_tier({"analysis_tier": "essential"}), "essential")
        self.assertEqual(quality_metrics_for_tier("essential"), ("topiq", "lpips"))
        self.assertEqual(quality_metrics_for_tier("balanced"), ("topiq", "lpips"))
        self.assertNotIn("dreamsim", required_modules("essential"))
        self.assertNotIn("dreamsim", required_modules("balanced"))
        self.assertIn("id_sim", required_modules("full"))

    def test_model_cache_configuration_makes_timm_downloads_explicit(self):
        with tempfile.TemporaryDirectory() as directory:
            configure_model_caches(Path(directory))
            self.assertEqual(os.environ["TIMM_USE_OLD_CACHE"], "1")

    def test_weighted_harmonic_punishes_an_imbalanced_result(self):
        self.assertAlmostEqual(weighted_harmonic(98, 30), 41.5254237288, places=6)
        self.assertLess(weighted_harmonic(98, 30), 0.4 * 98 + 0.6 * 30)

    def test_score_indices_combines_looks_and_close_with_face_identity(self):
        scores = score_indices(topiq_raw=0.98, lpips_raw=0.70, identity_raw=0.30)
        self.assertAlmostEqual(scores["looks_index"], 98.0, places=6)
        self.assertAlmostEqual(scores["perceptual_close_index"], 30.0, places=6)
        self.assertAlmostEqual(scores["identity_close_index"], 30.0, places=6)
        self.assertAlmostEqual(scores["close_index"], weighted_harmonic(30, 30), places=6)
        self.assertAlmostEqual(scores["overall_index"], weighted_harmonic(98, 30), places=6)

    def test_score_indices_falls_back_to_perceptual_close_without_identity(self):
        scores = score_indices(topiq_raw=0.92, lpips_raw=0.16)
        self.assertAlmostEqual(scores["looks_index"], 92.0, places=6)
        self.assertAlmostEqual(scores["perceptual_close_index"], 84.0, places=6)
        self.assertIsNone(scores["identity_close_index"])
        self.assertAlmostEqual(scores["close_index"], 84.0, places=6)
        self.assertAlmostEqual(scores["overall_index"], weighted_harmonic(92, 84), places=6)

    def test_progress_protocol_is_bounded_and_machine_readable(self):
        stream = io.StringIO()
        emit_progress(1.5, "candidate 1\ncomplete", stream=stream)
        self.assertEqual(stream.getvalue(), "GRAIN_PROGRESS\t1\tcandidate 1 complete\n")

    def test_model_download_resumes_a_stable_partial_and_reports_bytes(self):
        class Response:
            status = 206
            headers = {"Content-Length": "3"}

            def __enter__(self):
                return self

            def __exit__(self, *_):
                return False

            def read(self, _):
                if hasattr(self, "finished"):
                    return b""
                self.finished = True
                return b"def"

        with tempfile.TemporaryDirectory() as directory:
            target = Path(directory) / "model.pth"
            target.with_name("model.pth.partial").write_bytes(b"abc")
            events = []
            with patch("analysis_engine.urlopen", return_value=Response()) as request:
                ensure_cached_download(
                    "https://models.example/model.pth",
                    target,
                    "DISTS backbone",
                    0.1,
                    0.3,
                    progress=lambda fraction, message: events.append((fraction, message)),
                )

            self.assertEqual(target.read_bytes(), b"abcdef")
            self.assertEqual(request.call_args.args[0].headers["Range"], "bytes=3-")
            self.assertEqual(events[-1], (0.3, "DISTS backbone ready (6 B)"))

    def test_model_download_restarts_when_server_ignores_range(self):
        class Response:
            status = 200
            headers = {"Content-Length": "3"}

            def __enter__(self):
                return self

            def __exit__(self, *_):
                return False

            def read(self, _):
                if hasattr(self, "finished"):
                    return b""
                self.finished = True
                return b"new"

        with tempfile.TemporaryDirectory() as directory:
            target = Path(directory) / "model.pth"
            target.with_name("model.pth.partial").write_bytes(b"old")
            with patch("analysis_engine.urlopen", return_value=Response()):
                ensure_cached_download(
                    "https://models.example/model.pth",
                    target,
                    "model",
                    0.1,
                    0.3,
                    progress=lambda *_: None,
                )
            self.assertEqual(target.read_bytes(), b"new")

    def test_model_download_removes_a_failed_integrity_check(self):
        class Response:
            status = 200
            headers = {"Content-Length": "5"}

            def __enter__(self):
                return self

            def __exit__(self, *_):
                return False

            def read(self, _):
                if hasattr(self, "finished"):
                    return b""
                self.finished = True
                return b"wrong"

        with tempfile.TemporaryDirectory() as directory:
            target = Path(directory) / "model.pth"
            with patch("analysis_engine.urlopen", return_value=Response()):
                with self.assertRaisesRegex(RuntimeError, "integrity check"):
                    ensure_cached_download(
                        "https://models.example/model.pth",
                        target,
                        "model",
                        0.1,
                        0.3,
                        hash_prefix="00000000",
                        progress=lambda *_: None,
                    )
            self.assertFalse(target.exists())
            self.assertFalse(target.with_name("model.pth.partial").exists())

    def test_mocked_analyze_keeps_essential_on_the_fast_metric_set(self):
        self._assert_mocked_analyze_tier("essential", expect_deep_audit=False)

    def test_mocked_analyze_runs_balanced_face_path_without_deep_audit(self):
        result = self._assert_mocked_analyze_tier("balanced", expect_deep_audit=False)
        self.assertEqual(result["candidates"][0]["face_check_status"], "no_faces")

    def test_mocked_analyze_keeps_full_deep_audit_available(self):
        self._assert_mocked_analyze_tier("full", expect_deep_audit=True)

    def _assert_mocked_analyze_tier(self, tier, *, expect_deep_audit):
        try:
            import torch
        except ModuleNotFoundError:
            self.skipTest("analysis runtime is not installed")
        from PIL import Image

        class Metric:
            def __call__(self, first, second=None):
                if second is not None and first.shape[0] > 1:
                    return torch.full((first.shape[0],), 0.12)
                return torch.tensor([0.12])

        class FakeModels:
            def __init__(self, _model_root, selected_tier):
                self.tier = selected_tier
                self.torch = torch
                self.device = torch.device("cpu")
                self.lpips = Metric()
                self.topiq = Metric()
                self.dists = Metric() if selected_tier == "full" else None
                self.musiq = None
                self.clipiqa = None
                self.dreamsim = None
                self.dream_preprocess = None
                self._adaface_status = "not_in_pack" if selected_tier == "essential" else "model_unavailable"

            def idsim(self):
                raise AssertionError("mock smoke must not load ID-Sim")

            def adaface(self):
                if self.tier != "essential":
                    class EmptyFaceDetector:
                        @staticmethod
                        def align_multi(_image, limit=None):
                            return [], []

                    return object(), EmptyFaceDetector()
                return None, None

        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            original_path = root / "original.png"
            candidate_path = root / "candidate.png"
            Image.new("RGB", (96, 64), (120, 80, 40)).save(original_path)
            Image.new("RGB", (96, 64), (118, 82, 44)).save(candidate_path)
            request = {
                "tier": tier,
                "model_root": str(root / "models"),
                "original": str(original_path),
                "candidates": [{"id": "candidate", "path": str(candidate_path)}],
            }
            with patch("analysis_engine.Models", FakeModels), patch(
                "analysis_engine._align_and_redegrade",
                side_effect=lambda _original, candidate: (candidate, True, True),
            ):
                result = analyze(request)

        candidate = result["candidates"][0]
        self.assertEqual(result["tier"], tier)
        self.assertIn("lpips_alexnet", result["active_metrics"])
        self.assertEqual(candidate["fidelity_pass"], True)
        self.assertIsNotNone(candidate["overall_index"])
        self.assertEqual(candidate["roundtrip_dists"] is not None, expect_deep_audit)
        self.assertEqual(candidate["worst_patch_dists"] is not None, expect_deep_audit)
        return result


if __name__ == "__main__":
    unittest.main()
