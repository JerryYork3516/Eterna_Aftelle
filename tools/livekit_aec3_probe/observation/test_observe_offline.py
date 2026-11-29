"""Synthetic verifier checks. No framework or device access required."""

import contextlib
import io
import json
from pathlib import Path
import struct
import tempfile
from types import SimpleNamespace
import unittest
from unittest.mock import patch

import observe_offline as probe


def fixture(corrupt_kind=None, broken_span=False):
    def record(kind, start, end, value, count, flags=0, rate=16000, detail=0):
        if kind == corrupt_kind and start >= 0:
            value = 99
        prefix = probe.TRACE_PREFIX.pack(start, end, 1, 5, detail, kind, flags, rate, count, 0, 0)
        return prefix + struct.pack("<480f", *([value] * count), *([0] * (480 - count)))

    capture = [record(probe.TRACE_INIT, 0, 0, 0, 0, probe.TRACE_LINEAR_ENABLED)]
    render = []
    for index in range(5):
        begin = index * 64
        end = begin + 64
        choose_e = index % 2 == 0
        flags = probe.TRACE_SUPPRESSION_APPLIED | (probe.TRACE_SELECTED_E if choose_e else 0)
        capture.extend((record(probe.TRACE_INPUT_BLOCK, begin, end, 2, 64),
                        record(probe.TRACE_LINEAR_BLOCK, begin, end, 3, 64),
                        record(probe.TRACE_SELECTED_INPUT, begin, end, 3 if choose_e else 2, 64, flags),
                        record(probe.TRACE_SELECTED_FFT, begin - 64, end, 0, 130, flags, detail=begin),
                        record(probe.TRACE_SUPPRESSED_BLOCK, begin, end, 4, 64, flags, detail=begin - 64),
                        record(probe.TRACE_ALIGNED_RENDER, begin, end, 5, 64),
                        record(probe.TRACE_RENDER_BLOCK, begin, end, 5, 64),
                        record(probe.TRACE_DELAY, begin, end, 0, 0, probe.TRACE_DELAY_VALID, detail=2)))
    for index in range(2):
        begin = index * 160
        end = begin + 160
        capture.append(record(probe.TRACE_INPUT_FRAME, begin, end, 2, 160))
        for kind, value in ((probe.TRACE_LINEAR_FRAME, 3), (probe.TRACE_OUTPUT_FRAME, 4)):
            # First frame consists of 64 framer-padding zeros and 96 real samples.
            start = begin - 64
            stop = end - 64 + (1 if broken_span and index == 0 else 0)
            boundary = record(kind, start, stop, value, 160)
            if index == 0:
                boundary = boundary[:probe.TRACE_PREFIX.size] + bytes(256) + boundary[probe.TRACE_PREFIX.size + 256:]
            capture.append(boundary)
        for kind in (probe.TRACE_PRE_POST_FILTER, probe.TRACE_CAPTURE_POST_INPUT, probe.TRACE_CAPTURE_POST_OUTPUT):
            capture.append(record(kind, begin - 64, end - 64, 6, 480, rate=48000))
        render.append(record(probe.TRACE_RENDER_FRAME, begin, end, 5, 160))
    header = probe.TRACE_HEADER.pack(1, probe.TRACE_RECORD_BYTES, len(capture), len(render))
    return header + b"".join((*capture, *render)), struct.pack("<960f", *([6] * 960))


class TraceVerification(unittest.TestCase):
    def check(self, content):
        payload, pcm = content
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "trace"
            path.write_bytes(payload)
            return probe.check_trace(path, pcm)

    def test_whole_trace_with_partial_blocks(self):
        result = self.check(fixture())
        self.assertEqual(result["suppression_selection"], {"E": 3, "Y": 2})
        self.assertEqual(result["delay_blocks_range"], [2, 2])

    def test_wrong_selected_input(self):
        with self.assertRaisesRegex(ValueError, "E/Y choice"):
            self.check(fixture(corrupt_kind=probe.TRACE_SELECTED_INPUT))

    def test_wrong_framed_output(self):
        with self.assertRaisesRegex(ValueError, "framed output differs"):
            self.check(fixture(corrupt_kind=probe.TRACE_OUTPUT_FRAME))

    def test_wrong_framing_interval(self):
        with self.assertRaisesRegex(ValueError, "unexpected observation span"):
            self.check(fixture(broken_span=True))


class SampleComparison(unittest.TestCase):
    def compare(self, mode, left_value, right_value):
        with tempfile.TemporaryDirectory() as tmp, patch.object(probe, "FRAMES", 2), \
                contextlib.redirect_stdout(io.StringIO()):
            root = Path(tmp)
            left = root / "left"
            right = root / "right"
            for folder, value in ((left, left_value), (right, right_value)):
                folder.mkdir()
                rebuilt = mode == "cross-build" and folder == right
                result = {"schema_version": 1, "release": probe.RELEASE, "webrtc_revision": probe.REVISION,
                          "fixture_sha256": "fixture", "sample_rate_hz": probe.RATE, "frames": probe.FRAMES,
                          "device_io_attempted": 0, "explicit_field_trial_overrides": [],
                          "framework_build": {"variant": "baseline" if rebuilt else "published"},
                          "observation": "off", "framework_sha256": "new" if rebuilt else probe.PUBLISHED_SHA,
                          "arms": {}}
                for arm in probe.TRIALS:
                    pcm = folder / (arm + ".f32le")
                    pcm.write_bytes(struct.pack("<2f", value, value))
                    result["arms"][arm] = {"sha256": probe.sha256(pcm)}
                (folder / "result.json").write_text(json.dumps(result))
            return probe.compare(SimpleNamespace(mode=mode, left=left, right=right))

    def test_limit_fixed_at_one_pcm_step(self):
        self.assertEqual(self.compare("cross-build", 1.0, 2.0), 0)
        self.assertEqual(self.compare("cross-build", 1.0, 2.25), 1)

    def test_repeat_requires_float_bits(self):
        self.assertEqual(self.compare("repeat", 0.0, 0.0), 0)
        self.assertEqual(self.compare("repeat", 0.0, -0.0), 1)


if __name__ == "__main__":
    unittest.main()
