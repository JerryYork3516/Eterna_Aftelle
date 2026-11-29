import copy
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

import numpy as np

import analyze_paired_capture as paired


class PairedCaptureTests(unittest.TestCase):
    def test_solo_and_recovery_find_the_same_known_sample_offset(self):
        rng = np.random.default_rng(1234)
        raw = rng.normal(0, 0.02, paired.CAPTURE_FRAMES)
        delay = 840
        wet = np.r_[np.zeros(delay), raw[:-delay] * 0.9]
        result = paired.paired_alignment(raw, wet)
        for window in result.values():
            self.assertEqual(window["lag_samples"], delay)
            self.assertEqual(window["lag_ms"], 17.5)
            self.assertGreater(window["match"]["ncc"], 0.999)
            self.assertLess(window["match"]["wrong_shift_max_abs_ncc"], 0.1)
            self.assertLess(window["match"]["reversed_at_match_abs_ncc"], 0.1)
            self.assertAlmostEqual(window["broadband_post_minus_pre_db"], 20 * np.log10(0.9), places=8)

    def test_linear_reference_projection_recovers_known_attenuation(self):
        rng = np.random.default_rng(1234)
        fixture = rng.normal(0, 0.04, 4 * paired.CAPTURE_RATE)
        raw = np.zeros(paired.CAPTURE_FRAMES)
        offset = 3 * paired.CAPTURE_RATE
        raw[offset:offset + len(fixture)] = fixture
        result = paired.resident_projection(raw, 0.25 * raw, fixture, paired.CAPTURE_RATE)
        self.assertEqual(result["before"]["full_match"]["sample_index"], 3 * paired.REFERENCE_RATE)
        self.assertEqual(result["after"]["full_match"]["sample_index"], 3 * paired.REFERENCE_RATE)
        for label in ("full_projection_dbfs", "burst_projection_dbfs"):
            self.assertAlmostEqual(result["after"][label] - result["before"][label], 20 * np.log10(0.25), places=8)

    def test_silence_is_not_a_valid_match(self):
        with self.assertRaisesRegex(ValueError, "silent match template"):
            paired.normalized_match(np.zeros(32), np.ones(64), 0, 32, 2)
        with self.assertRaisesRegex(ValueError, "silent comparison search"):
            paired.normalized_match(np.arange(32), np.zeros(64), 0, 32, 2)

    def test_hash_and_run_binding_reject_mismatched_inputs(self):
        with tempfile.TemporaryDirectory() as location:
            directory = Path(location)
            before, after, reference, diagnostics = [directory / key for key in ("pre", "post", "fixture", "evidence")]
            for file in (before, after, reference):
                file.write_bytes(file.name.encode())
            identities = {
                "captureWAVSHA256": paired.digest(after),
                "residentWAVSHA256": paired.digest(reference),
                "buildBinarySHA256": "sample_binary",
            }
            facts = dict(paired.FACTS)
            facts.update(dict.fromkeys((
                "capture_before_first_host_ticks", "capture_before_first_frame_offset",
                "capture_post_first_callback_host_ticks", "trial_start_host_ticks"
            ), 0))
            report = {
                "backend": "livekit_webrtc_aec3",
                "outcome": "completed",
                "runID": "test",
                **identities,
                "liveKitEvidence": {
                    "runID": "test", "status": "completed", "phaseSequence": paired.STAGES,
                    "echoedRunIDVerified": True, "stopVerified": True, "childExitStatus": 0, "failures": [],
                    "beforeWAVSHA256": paired.digest(before), "wavSHA256": paired.digest(after),
                    "residentSHA256": paired.digest(reference), "helperSHA256": "sample_helper",
                    "frameworkSHA256": "sample_framework", "facts": facts,
                },
            }
            with patch.object(paired, "RESIDENT_DIGEST", paired.digest(reference)):
                diagnostics.write_text(json.dumps(report))
                result = paired.verify(before, after, reference, diagnostics, {})
                self.assertTrue(result["same_run_binding_verified"])
                self.assertNotIn("runID", json.dumps(result))
                mismatched = copy.deepcopy(report)
                mismatched["liveKitEvidence"]["runID"] = "other"
                diagnostics.write_text(json.dumps(mismatched))
                with self.assertRaisesRegex(ValueError, "same-run binding"):
                    paired.verify(before, after, reference, diagnostics, {})
                diagnostics.write_text(json.dumps(report))
                before.write_bytes(b"mismatch")
                with self.assertRaisesRegex(ValueError, "before WAV digest mismatch"):
                    paired.verify(before, after, reference, diagnostics, {})


if __name__ == "__main__":
    unittest.main()
