#!/usr/bin/env python3
"""Verify and analyze a Stage 7.5.11 paired capture without exporting private data."""

import argparse
from hashlib import sha256
import json
from math import gcd
from pathlib import Path
import sys
import wave

import numpy as np
import scipy
from scipy import signal


CAPTURE_RATE = 48_000
CAPTURE_FRAMES = CAPTURE_RATE * 15
REFERENCE_RATE = 16_000
RESIDENT_DIGEST = "774e450ce1ff92402051f89ae4fcd537d74367deff9c2f92670ba0f6637d47ea"
STAGES = ["solo", "overlap", "recovery", "quiet", "stopping"]
ALIGN_BAND = (1_500, 7_500)
ECHO_BAND = (1_200, 3_000)
VOICE_BANDS = [(110, 150), (225, 260), (450, 550)]
VOICE_WINDOW = (7.05, 7.20)
ALIGN_WINDOWS = {"solo": (1.10, 2.80), "recovery": (8.15, 10.75)}
FACTS = {
    "fact_capture_before_source": "adm_input_mixer_pre_apm",
    "capture_before_frames": CAPTURE_FRAMES,
    "capture_before_rate": CAPTURE_RATE,
    "mono_frames": CAPTURE_FRAMES,
    "capture_post_rate": CAPTURE_RATE,
    "fact_evidence_complete": 1,
    "fact_native_started": 1,
    "fact_native_start_status": 0,
    "fact_native_stop_status": 0,
    "adm_stop_release": 1,
    "admitted_probe_callbacks_drained": 1,
    "fact_route_input": "TinyUSB",
    "fact_route_output": "Mac_mini_speaker",
    "fact_route_input_default_match": 1,
    "fact_route_output_default_match": 1,
    "fact_route_topology": "shared_aggregate",
    "fact_standard_mic_mode": 1,
    "fact_vp_input_node_active": 0,
    "pcm16_clipped": 0,
}
for stage in ("pre", "post"):
    for key, value in {
        "aec3": 1, "factory_aec3": 1, "ns": 0, "gc1": 0, "gc2": 0, "hpf": 0,
    }.items():
        FACTS[f"fact_apm_{stage}_{key}"] = value
    for key in ("active", "requested", "allowed"):
        FACTS[f"fact_vp_{stage}_{key}"] = 0
FACTS["fact_vp_pre_scope"] = "stopped"
FACTS["fact_vp_post_scope"] = "running"


def require(condition, diagnosis):
    if not condition:
        raise ValueError(diagnosis)


def digest(path):
    with path.open("rb") as file:
        summary = sha256()
        for block in iter(lambda: file.read(1 << 20), b""):
            summary.update(block)
        return summary.hexdigest()


def load_wav(path, paired):
    with wave.open(str(path)) as wav:
        rate, frames = wav.getframerate(), wav.getnframes()
        require(wav.getnchannels() == 1 and wav.getsampwidth() == 2, "expected mono PCM16 WAV")
        require(1 <= frames <= 15 * rate and 16_000 <= rate <= 48_000, "unexpected WAV length or rate")
        if paired:
            require((rate, frames) == (CAPTURE_RATE, CAPTURE_FRAMES), "incomplete paired capture")
        pcm = np.frombuffer(wav.readframes(frames), dtype="<i2").astype(np.float64) / 32768
        require(pcm.size == frames, "truncated WAV")
        return rate, pcm


def verify(before, after, reference, diagnostics, artifacts):
    report = json.loads(diagnostics.read_bytes())
    evidence = report["liveKitEvidence"]
    facts = evidence["facts"]
    require(report["backend"] == "livekit_webrtc_aec3", "wrong backend")
    require(report["outcome"] == evidence["status"] == "completed", "trial did not complete")
    require(report["runID"].casefold() == evidence["runID"].casefold() and evidence["echoedRunIDVerified"],
            "unverified same-run binding")
    require(evidence["phaseSequence"] == STAGES and not evidence["failures"], "invalid phase or failure evidence")
    require(evidence["stopVerified"] and evidence["childExitStatus"] == 0, "unverified orderly stop")
    for key, expectation in FACTS.items():
        require(facts.get(key) == expectation, "unexpected diagnostic field: " + key)

    hashes = {
        "capture_before_sha256": digest(before),
        "capture_post_sha256": digest(after),
        "resident_sha256": digest(reference),
        "app_debug_binary_sha256": report["buildBinarySHA256"],
        "helper_sha256": evidence["helperSHA256"],
        "framework_sha256": evidence["frameworkSHA256"],
    }
    require(hashes["capture_before_sha256"] == evidence["beforeWAVSHA256"], "before WAV digest mismatch")
    require(hashes["capture_post_sha256"] == evidence["wavSHA256"] == report["captureWAVSHA256"],
            "post WAV digest mismatch")
    require(hashes["resident_sha256"] == evidence["residentSHA256"] == report["residentWAVSHA256"] == RESIDENT_DIGEST,
            "resident digest mismatch")
    for label, path in artifacts.items():
        require(digest(path) == hashes[label], label + " mismatch")
    return {
        "same_run_binding_verified": True,
        "frames_per_capture": CAPTURE_FRAMES,
        "capture_rate_hz": CAPTURE_RATE,
        "duration_seconds": 15,
        "sha256": hashes,
        "local_artifact_matches": sorted(artifacts),
        "configuration_and_stop_facts": {key: facts[key] for key in FACTS},
        "reported_start_observations": {
            key: facts[key] for key in (
                "capture_before_first_host_ticks", "capture_before_first_frame_offset",
                "capture_post_first_callback_host_ticks", "trial_start_host_ticks"
            )
        },
    }


def resample(samples, original_rate, target_rate):
    common = gcd(original_rate, target_rate)
    return signal.resample_poly(samples, target_rate // common, original_rate // common)


def bandpass(samples, rate, band):
    sos = signal.butter(4, band, btype="bandpass", fs=rate, output="sos")
    return signal.sosfiltfilt(sos, samples)


def bounds(window, rate):
    return tuple(round(t * rate) for t in window)


def normalized_match(template, comparison, match_start, match_end, exclusion, absolute=False):
    """Zero-mean NCC for every candidate start, inclusive; exclude nearby peaks for wrong-shift control."""
    n = len(template)
    require(0 <= match_start <= match_end <= len(comparison) - n, "invalid match bounds")
    centered = template - np.mean(template)
    template_energy = float(np.sum(centered * centered))
    require(template_energy > n * 1e-14, "silent match template")
    search = comparison[match_start:match_end + n]
    energy = np.r_[0, np.cumsum(search * search)]
    integral = np.r_[0, np.cumsum(search)]
    local_energy = energy[n:] - energy[:-n] - (integral[n:] - integral[:-n]) ** 2 / n
    top = signal.correlate(search, centered, mode="valid", method="fft")
    available = local_energy > n * 1e-12
    require(np.any(available), "silent comparison search")
    ncc = np.divide(top, np.sqrt(template_energy * np.maximum(local_energy, 0)),
                    out=np.zeros_like(top), where=available)
    ncc = np.clip(ncc, -1, 1)
    scores = np.where(available, np.abs(ncc) if absolute else ncc, -np.inf)
    peak = int(np.argmax(scores))
    wrong = np.abs(ncc[np.abs(np.arange(len(ncc)) - peak) > exclusion])
    require(wrong.size > 0, "no wrong-shift controls")
    matched = search[peak:peak + n]
    reversed_template = centered[::-1]
    matched = matched - np.mean(matched)
    scale = np.sqrt(template_energy * np.sum(matched * matched))
    peak_ncc = float(np.sum(centered * matched) / scale)
    reversed_ncc = float(np.sum(reversed_template * matched) / scale)
    return {
        "sample_index": match_start + peak,
        "ncc": peak_ncc,
        "wrong_shift_max_abs_ncc": float(np.max(wrong)),
        "reversed_at_match_abs_ncc": abs(reversed_ncc),
    }


def dbfs(samples):
    return float(20 * np.log10(max(1e-12, np.sqrt(np.mean(samples * samples)))))


def projection_dbfs(template, matched):
    template = template - np.mean(template)
    matched = matched - np.mean(matched)
    gain = float(np.sum(template * matched)) / float(np.sum(template * template))
    return dbfs(template * gain)


def paired_alignment(before, after):
    pre = bandpass(before, CAPTURE_RATE, ALIGN_BAND)
    post = bandpass(after, CAPTURE_RATE, ALIGN_BAND)
    broad_pre = bandpass(before, CAPTURE_RATE, (150, 5_000))
    broad_post = bandpass(after, CAPTURE_RATE, (150, 5_000))
    results = {}
    for name, window in ALIGN_WINDOWS.items():
        start, end = bounds(window, CAPTURE_RATE)
        match = normalized_match(pre[start:end], post, start - 2_400, start + 2_400, 240)
        lag = match["sample_index"] - start
        results[name] = {
            "window_seconds": window,
            "lag_samples": lag,
            "lag_ms": lag * 1_000 / CAPTURE_RATE,
            "match": match,
            "broadband_post_minus_pre_db": dbfs(broad_post[start + lag:end + lag]) - dbfs(broad_pre[start:end]),
        }
    return results


def resident_projection(before, after, fixture, fixture_rate):
    template = bandpass(resample(fixture, fixture_rate, REFERENCE_RATE), REFERENCE_RATE, ECHO_BAND)
    early, late = bounds((2.5, 4.0), REFERENCE_RATE)
    burst_start, burst_end = bounds((2.8, 3.5), REFERENCE_RATE)
    results = {}
    for key, capture in (("before", before), ("after", after)):
        comparison = bandpass(resample(capture, CAPTURE_RATE, REFERENCE_RATE), REFERENCE_RATE, ECHO_BAND)
        full = normalized_match(template, comparison, early, late, 400, absolute=True)
        index = full["sample_index"]
        burst_template = template[burst_start:burst_end]
        burst_base = index + burst_start
        burst = normalized_match(burst_template, comparison, burst_base - 480, burst_base + 480, 40, absolute=True)
        targeted = normalized_match(burst_template, comparison, burst_base - 40, burst_base + 40, 1,
                                    absolute=True)["sample_index"]
        results[key] = {
            "full_match": full,
            "full_projection_dbfs": projection_dbfs(template, comparison[index:index + len(template)]),
            "burst_match": burst,
            "burst_projection_start_seconds": targeted / REFERENCE_RATE,
            "burst_projection_dbfs": projection_dbfs(burst_template, comparison[targeted:targeted + len(burst_template)]),
        }
    return results


def local_voice(before, after, fixture, fixture_rate, lag, reference_start_seconds):
    start, end = bounds(VOICE_WINDOW, CAPTURE_RATE)
    reference = resample(fixture, fixture_rate, CAPTURE_RATE)
    ref_start = start - round(reference_start_seconds * CAPTURE_RATE)
    rows = []
    for band in VOICE_BANDS:
        pre = bandpass(before, CAPTURE_RATE, band)
        post = bandpass(after, CAPTURE_RATE, band)
        resident = bandpass(reference, CAPTURE_RATE, band)
        pre_db = dbfs(pre[start:end])
        post_db = dbfs(post[start + lag:end + lag])
        rows.append({
            "band_hz": band,
            "before_dbfs": pre_db,
            "after_dbfs": post_db,
            "after_minus_before_db": post_db - pre_db,
            "resident_asset_same_window_dbfs": dbfs(resident[ref_start:ref_start + end - start]),
        })
    return rows


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ("before", "after", "resident", "diagnostics"):
        parser.add_argument(name, type=Path)
    for name in ("app-debug-binary", "helper", "framework"):
        parser.add_argument("--" + name, type=Path, help="optional preserved local artifact to match diagnostic digest")
    args = parser.parse_args()
    artifacts = {
        key + "_sha256": value
        for key, value in (("app_debug_binary", args.app_debug_binary), ("helper", args.helper),
                           ("framework", args.framework))
        if value is not None
    }
    try:
        audit = verify(args.before, args.after, args.resident, args.diagnostics, artifacts)
        _, before = load_wav(args.before, paired=True)
        _, after = load_wav(args.after, paired=True)
        rate, fixture = load_wav(args.resident, paired=False)
        alignment = paired_alignment(before, after)
        projection = resident_projection(before, after, fixture, rate)
        voice = local_voice(before, after, fixture, rate, alignment["solo"]["lag_samples"],
                            projection["before"]["full_match"]["sample_index"] / REFERENCE_RATE)
    except (KeyError, ValueError, OSError, wave.Error) as error:
        # Do not attach private paths to reproducible output.
        message = str(error) if isinstance(error, ValueError) and not isinstance(error, json.JSONDecodeError) else type(error).__name__
        parser.exit(1, "Paired capture validation failed: " + message + "\n")
    print(json.dumps({
        "schema_version": 1,
        "dependencies": {"python": ".".join(map(str, sys.version_info[:3])),
                         "numpy": np.__version__, "scipy": scipy.__version__},
        "evidence": audit,
        "methods": {
            "filter": "order-4 Butterworth bandpass as SOS; forward/backward filter on the entire file",
            "capture_alignment": "positive zero-mean NCC at 48 kHz, search ±50 ms, wrong-shift guard ±5 ms",
            "capture_alignment_band_hz": ALIGN_BAND,
            "reference_match": "polyphase downsample to 16 kHz then zero-mean absolute NCC; full search 2.5–4.0 s and wrong-shift guard ±25 ms",
            "reference_band_hz": ECHO_BAND,
            "burst_fixture_window_seconds": (2.8, 3.5),
            "reference_projection": "RMS of the least-squares signed reference projection; burst search restricted to ±2.5 ms around the full match; not ERLE",
            "voice_window_before_seconds": VOICE_WINDOW,
            "voice_window_after_seconds": tuple(t + alignment["solo"]["lag_samples"] / CAPTURE_RATE for t in VOICE_WINDOW),
        },
        "alignment": alignment,
        "resident_reference": projection,
        "local_narrowband_voice": voice,
    }, ensure_ascii=False, indent=2, allow_nan=False))


if __name__ == "__main__":
    main()
