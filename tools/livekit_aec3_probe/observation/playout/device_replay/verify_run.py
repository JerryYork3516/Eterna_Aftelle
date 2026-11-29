"""Reproduce the recorded digital conversion for run 8D85E0D5. All PCM stays local."""

from array import array
from bisect import bisect_right
from collections import Counter
from fractions import Fraction
from hashlib import sha256
import json
from pathlib import Path
import runpy
from struct import Struct, unpack_from
import subprocess
import sys

RUN_ID = "8D85E0D5-C879-45D4-AE23-E084EF630D6F"
RESIDENT_SHA256 = "774e450ce1ff92402051f89ae4fcd537d74367deff9c2f92670ba0f6637d47ea"
CALIBRATION_BLOCK = 301
TRACE = Struct("<qqQqq6I")
MIXER_RATE = 48000


def require(ok, name):
    if not ok:
        raise ValueError(f"EVIDENCE_INSUFFICIENT {name}")


def digest(path):
    hash_ = sha256()
    with path.open("rb") as file:
        for chunk in iter(lambda: file.read(1024 * 1024), b""):
            hash_.update(chunk)
    return hash_.hexdigest()


def unpack_pcm(kind, raw):
    pcm = array(kind)
    pcm.frombytes(raw)
    return pcm


def reference(path):
    data = path.read_bytes()
    abi, size, capture, render = unpack_from("<4I", data)
    require(abi == 1 and size == 1984 and len(data) == 16 + size * (capture + render),
            "reference layout")
    frames, calls = {}, {}
    for offset in range(16 + capture * size, len(data), size):
        begin, end, epoch, host, _, kind, _, rate, count, band, channel = TRACE.unpack_from(data, offset)
        require(kind == 15 and rate == 16000 and end - begin == count == 160 and channel == 0,
                "reference coverage")
        key = epoch, begin, band, channel
        require(key not in frames, "duplicate reference key")
        frames[key] = data[offset + 64:offset + 64 + count * 4]
        if band == 0:
            calls[epoch, begin] = host
    require(bool(calls) and all((e, s) in calls for (e, s, _, _) in frames), "missing reference call")
    previous = None
    for epoch, begin in calls:
        require((previous is None and begin == 0) or
                (previous is not None and
                 ((epoch == previous[0] and begin == previous[1] + 160) or
                  (epoch > previous[0] and begin == 0))), "reference sequence")
        previous = epoch, begin
    return calls, frames


def first_reference_signal(calls, frames):
    active = set()
    for (epoch, begin, _, _), data in frames.items():
        if any(unpack_pcm("f", data)):
            active.add((epoch, begin))
    return next(i for i, call in enumerate(calls) if call in active)


def replay(results, image, resident, calls, block, name):
    stem = results / name
    command = ["/usr/bin/sandbox-exec", "-p", "(version 1)(allow default)(deny network*)",
               str(results / "replay"), str(image), str(resident), str(calls), str(block), str(stem)]
    with (results / (name + ".log")).open("x") as log:
        subprocess.run(command, stdout=log, stderr=subprocess.STDOUT, check=True)
    return stem


def lock_reference(results, image, resident, original_calls, original_frames):
    # The recorded playout sidecar has not been opened at this point.
    calibration = replay(results, image, resident, len(original_calls), CALIBRATION_BLOCK, "calibration")
    probe_calls, probe_frames = reference(calibration.with_suffix(".aec.bin"))
    actual_onset = first_reference_signal(original_calls, original_frames)
    calibration_onset = first_reference_signal(probe_calls, probe_frames)
    block = CALIBRATION_BLOCK + (actual_onset - calibration_onset)
    require(2 <= block < len(original_calls), "reference-selected activation outside the run")
    locked = replay(results, image, resident, len(original_calls), block, "reference-locked")
    replay_calls, replay_frames = reference(locked.with_suffix(".aec.bin"))
    require(list(original_calls) == list(replay_calls) and replay_frames.keys() == original_frames.keys(),
            "fixed reference intervals differ")
    different = sum(original_frames[key] != replay_frames[key] for key in original_frames)
    require(different == 0, "fixed reference PCM differs")
    return locked, {
        "selection_input": "AEC3 render reference only",
        "calibration_activation_block_zero_based": CALIBRATION_BLOCK,
        "calibration_first_nonzero_reference_call_zero_based": calibration_onset,
        "actual_first_nonzero_reference_call_zero_based": actual_onset,
        "locked_activation_block_zero_based": block,
        "transport_fitted_parameters": [],
        "records_compared": len(original_frames),
        "float_samples_compared": sum(len(value) // 4 for value in original_frames.values()),
        "different_records": different,
    }


def clock_metrics(transport, source, mixer, calls, numerator, denominator):
    require(list((r[7], r[8]) for r in transport) == list(calls), "AEC3 dispatch link order")
    require([row[6] for row in source] == list(range(1, len(source) + 1)), "source callback identity")
    for row in transport:
        parent = row[6]
        require(0 < parent <= len(source), "transport parent range")
        parent_row = source[parent - 1]
        require(parent_row[0] <= row[0] < parent_row[1] and parent_row[3] <= row[3], "transport parent timing")
    us_per_tick = Fraction(numerator, denominator * 1000)
    request_delays = [(r[3] * numerator) // denominator - calls[r[7], r[8]] for r in transport]
    require(min(request_delays) >= 0, "AEC3 call timestamp follows transport return")
    require(all(r[10] == 3 and r[5] == r[0] for r in [*source, *mixer]), "sample clock coverage")
    require(all(b[4] > a[4] for rows in (source, mixer) for a, b in zip(rows, rows[1:])),
            "graph host time is not monotonic")
    source_starts = [row[0] for row in source]
    residuals = []
    exact = 0
    for row in mixer:
        i = bisect_right(source_starts, row[0]) - 1
        require(i >= 0, "mixer time before source")
        a = source[i]
        if a[0] == row[0]:
            projected = Fraction(a[4])
            exact += 1
        else:
            require(i + 1 < len(source), "mixer time beyond source anchors")
            b = source[i + 1]
            projected = Fraction(a[4]) + (b[4] - a[4]) * Fraction(row[0] - a[0], b[0] - a[0])
        residuals.append(float((row[4] - projected) * us_per_tick))
    require(max(map(abs, residuals)) < 1000000 / MIXER_RATE, "graph host association exceeds one sample")
    return {
        "aec_to_transport_return_min_ns": min(request_delays),
        "aec_to_transport_return_max_ns": max(request_delays),
        "mixer_boundaries": len(residuals),
        "shared_source_boundaries": exact,
        "mixer_minus_source_host_us_min": min(residuals),
        "mixer_minus_source_host_us_max": max(residuals),
        "mixer_minus_source_host_us_first": residuals[0],
        "mixer_minus_source_host_us_last": residuals[-1],
    }


def verify_playout(run, expected, calls, evidence):
    sidecar = run / "playout-observation.bin"
    require(digest(sidecar) == evidence["playoutObservationSHA256"], "playout archive digest")
    verifier = runpy.run_path(str(Path(__file__).resolve().parents[1] / "verify.py"))
    raw = sidecar.read_bytes()
    lanes = verifier["read_playout"](raw, RUN_ID)
    _, _, _, numerator, denominator = unpack_from("<5I", raw)
    transport, output = lanes["transport"]
    source, submitted = lanes["source"]
    mixer, mixed = lanes["mixer"]
    require(transport[0][11:] == source[0][11:] == (48000, 1, 1, 1) and mixer[0][11:] == (48000, 1, 3, 0),
            "negotiated format outside the fixed mono conversion")
    require(0 <= transport[-1][1] - source[-1][1] < 480 and source[-1][1] >= mixer[-1][1] == 720000,
            "compared digital coverage")
    timings = clock_metrics(transport, source, mixer, calls, numerator, denominator)
    pcm = unpack_pcm("h", submitted)
    active = [i for i, sample in enumerate(pcm) if sample]
    require(bool(active) and active[-1] < mixer[-1][1], "missing nonzero playback coverage")
    require(not any(output[len(submitted):]), "nonzero content in unconsumed transport tail")
    require(output == expected.read_bytes(), "independent transport PCM differs at the reference lock")
    require(output[:len(submitted)] == submitted, "first divergence in transport to source PCM")
    scaled = array("f", (value / 32768 for value in pcm[:mixer[-1][1]])).tobytes()
    require(scaled == mixed, "first divergence in source to mixer PCM")
    return {
        "transport_records": len(transport),
        "transport_returned_frames": transport[-1][1],
        "transport_vs_locked_replay_different_samples": 0,
        "source_records": len(source),
        "transport_vs_source_compared_frames": source[-1][1],
        "transport_vs_source_different_samples": 0,
        "mixer_records": len(mixer),
        "source_vs_mixer_compared_frames": mixer[-1][1],
        "source_vs_mixer_different_samples": 0,
        "active_interval_source_frames": [active[0], active[-1] + 1],
        "extra_silent_source_frames": source[-1][1] - mixer[-1][1],
        "queued_silent_transport_tail_frames": transport[-1][1] - source[-1][1],
        "clock_association": timings,
    }


def main(results, run, resident, image):
    diagnostic = json.loads((run / "diagnostics.json").read_text())
    evidence = diagnostic["liveKitEvidence"]
    require(run.name == "run-" + RUN_ID and diagnostic["runID"] == evidence["runID"] == RUN_ID and
            evidence["echoedRunIDVerified"], "run identity")
    require(evidence["status"] == "completed" and evidence["stopVerified"] and evidence["childExitStatus"] == 0
            and not evidence["failures"], "device recording incomplete")
    facts = evidence["facts"]
    require(facts["fact_native_started"] == facts["fact_apm_post_aec3"] == facts["fact_callbacks_drained"] == 1
            and facts["fact_vp_post_active"] == 0 and facts["render_pre_rate"] == 32000, "frozen APM route")
    require(diagnostic["captureWAVSHA256"] == evidence["wavSHA256"], "capture identity")
    require(digest(resident) == diagnostic["residentWAVSHA256"] == evidence["residentSHA256"] == RESIDENT_SHA256,
            "frozen asset identity")
    for file, key in (("capture-before.wav", "beforeWAVSHA256"), ("capture.wav", "wavSHA256"),
                      ("aec3-observation.bin", "observationSHA256")):
        require(digest(run / file) == evidence[key], key)
    calls, frames = reference(run / "aec3-observation.bin")
    replayed, alignment = lock_reference(results, image, resident, calls, frames)
    require(digest(resident) == RESIDENT_SHA256, "resident changed during reference replay")
    playout = verify_playout(run, replayed.with_suffix(".s16"), calls, evidence)
    print(json.dumps({"run_label": RUN_ID[:8], "result": "CONSISTENT_FOR_RUN",
                      "capture_device_runs": facts["fact_native_started"], "additional_device_runs": 0,
                      "livekit_webrtc": "150.7871.08",
                      "webrtc_revision": "7c1a802ab4e0d74f28ee997678346b3e753ef42a",
                      "reference_alignment": alignment, "playout": playout,
                      "physical_clock_alignment": "UNKNOWN",
                      "formal_test3": "BLOCKED"}, indent=2))


if __name__ == "__main__":
    main(*map(Path, sys.argv[1:]))
