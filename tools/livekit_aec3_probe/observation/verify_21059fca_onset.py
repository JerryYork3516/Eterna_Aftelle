#!/usr/bin/env python3
"""Recompute the 21059FCA onset measurements from local files."""

import argparse
from collections import Counter
import json
from pathlib import Path
from runpy import run_path
from struct import unpack_from
import subprocess

import numpy as np
from numpy.lib.stride_tricks import sliding_window_view
from scipy import signal
from scipy.linalg import solve
from scipy.linalg.blas import dgemv, dsyrk


HERE = Path(__file__).resolve().parent
PAIRED = run_path(str(HERE.parent / "analyze_paired_capture.py"))
PLAYOUT = run_path(str(HERE / "playout" / "verify.py"))
require = PAIRED["require"]
bandpass = PAIRED["bandpass"]
dbfs = PAIRED["dbfs"]

RUN_LABEL = "21059FCA"
WAV_RATE = 48_000
TRACE_RATE = 16_000
BLOCK = 64
FOCUS = (4.144, 4.224)  # AEC3 capture coordinates, selected after reviewing the run.
PHONE_BAND = (300, 1400)
PHONE_ANCHORS = ((0.3, 3.7), (8.15, 10.8))
TRAINING_WINDOWS = ((1.35, 3.77), (8.10, 10.75))
PLAYOUT_OFFSETS_SECONDS = (-0.5, 0.5)  # Playback reference time minus capture time.
PCM_FIELDS = {"ingress": 3, "linear_e": 4, "selected": 5, "suppressed": 7}
TRACE_RECORD = np.dtype([
    ("begin", "<i8"), ("end", "<i8"), ("epoch", "<u8"), ("host", "<i8"),
    ("detail", "<i8"), ("kind", "<u4"), ("flags", "<u4"), ("rate", "<u4"),
    ("count", "<u4"), ("band", "<u4"), ("channel", "<u4"), ("pcm", "<f4", (480,)),
])


def span(seconds, rate=TRACE_RATE):
    return slice(*(round(t * rate) for t in seconds))


def match(template, target, window, offsets, exclusion=0.015, rate=TRACE_RATE):
    section = span(window, rate)
    lo = max(0, section.start + round(offsets[0] * rate))
    hi = min(len(target) - (section.stop - section.start), section.start + round(offsets[1] * rate))
    result = PAIRED["normalized_match"](
        template[section], target, lo, hi, round(exclusion * rate), absolute=True,
    )
    result["offset_seconds"] = (result.pop("sample_index") - section.start) / rate
    return result


def read_trace(path):
    data = path.read_bytes()
    abi, width, capture_count, render_count = unpack_from("<4I", data)
    require(abi == 1 and width == TRACE_RECORD.itemsize == 1984, "unexpected AEC3 trace ABI")
    require(len(data) == 16 + width * (capture_count + render_count), "incomplete AEC3 trace")
    records = np.frombuffer(data, TRACE_RECORD, offset=16, count=capture_count)
    records = records[(records["channel"] == 0) & (records["band"] == 0)]
    epochs = Counter(records["epoch"][records["kind"] == 14].tolist())
    require(bool(epochs), "missing capture-post records")
    epoch = epochs.most_common(1)[0][0]
    active = records[records["epoch"] == epoch]
    return {
        int(kind): active[active["kind"] == kind]
        for kind in np.unique(active["kind"])
    }, epoch, (capture_count, render_count)


def capture_post_offset(rows, wav):
    post = rows[14]
    frames = WAV_RATE // 100
    require(np.all(post["rate"] == WAV_RATE) and np.all(post["count"] == frames)
            and np.all(np.diff(post["begin"]) == TRACE_RATE // 100), "invalid capture-post frames")
    pcm = np.clip(post["pcm"].ravel(), -32768, 32767)
    quantized = (np.sign(pcm) * np.floor(np.abs(pcm) + 0.5)).astype("<i2").tobytes()
    exported = (wav * 32768).astype("<i2").tobytes()
    offset = quantized.find(exported)
    require(offset >= 0 and offset % (2 * frames) == 0, "capture-post WAV differs from same-run trace")
    for kind in (12, 13):
        boundary = rows[kind]
        require(np.array_equal(boundary["begin"], post["begin"])
                and np.array_equal(boundary["pcm"], post["pcm"]), "later capture boundary altered PCM")
    return int(post["begin"][offset // (2 * frames)])


def internal_pcm(rows):
    ingress, linear, selected, output = (rows[kind] for kind in PCM_FIELDS.values())
    require(np.array_equal(linear["begin"], selected["begin"])
            and np.array_equal(selected["begin"], output["begin"])
            and np.array_equal(output["detail"], selected["begin"] - BLOCK)
            and np.array_equal(selected["flags"], output["flags"])
            and np.all(selected["flags"] & 2), "incomplete suppression block pairing")
    index = np.searchsorted(ingress["begin"], selected["begin"])
    require(np.array_equal(ingress["begin"][index], selected["begin"]), "missing capture block")
    use_e = (selected["flags"] & 1) != 0
    selected_pcm = np.where(use_e[:, None], linear["pcm"][:, :BLOCK], ingress["pcm"][index, :BLOCK])
    require(np.array_equal(selected_pcm, selected["pcm"][:, :BLOCK]), "recorded E/Y decision differs from PCM")
    # The synthesis output is delayed by one 4 ms block. The trace records its source interval in detail.
    signals = {}
    for name, kind in PCM_FIELDS.items():
        blocks = rows[kind]
        position = blocks["detail"] if kind == 7 else blocks["begin"]
        require(np.all(np.diff(position) == BLOCK) and np.all(blocks["count"] == BLOCK)
                and np.all(blocks["end"] - blocks["begin"] == BLOCK)
                and np.all(blocks["rate"] == TRACE_RATE), "invalid internal PCM span")
        pcm = blocks["pcm"][:, :BLOCK].ravel().astype("f8") / 32768
        require(np.isfinite(pcm).all(), "nonfinite internal PCM")
        start = int(position[0])
        signals[name] = np.pad(pcm, (start, 0)) if start >= 0 else pcm[-start:]
    return signals


def playout_pcm(run, diagnostic):
    data = (run / "playout-observation.bin").read_bytes()
    tracks = PLAYOUT["read_playout"](data, diagnostic["runID"])
    transport, transport_pcm = tracks["transport"]
    source, source_pcm = tracks["source"]
    mixer, mixer_pcm = tracks["mixer"]
    _, reference_spans = PLAYOUT["aec_records"](run / "aec3-observation.bin")
    require([(r[7], r[8]) for r in transport] == sorted(reference_spans), "AEC3/Transport span mismatch")
    require(source_pcm == transport_pcm[:len(source_pcm)], "Transport/Source samples differ")
    require(source[0][11:14] == (WAV_RATE, 1, 1) and mixer[0][11:14] == (WAV_RATE, 1, 3)
            and all(r[10] == 3 for r in source)
            and all(r[10] == 3 and r[5] == r[0] for r in mixer), "unsupported graph format or timeline")
    source_samples = np.frombuffer(source_pcm, "<i2")
    mixed_samples = np.frombuffer(mixer_pcm, "<f4")
    by_time = np.zeros(len(mixed_samples), dtype="f4")
    cursor, gaps = 0, []
    for row in source:
        begin = int(row[5])
        require(begin == row[5] and begin >= cursor, "overlapping or fractional Source spans")
        if begin > cursor and cursor < len(by_time):
            gaps.append([cursor, min(begin, len(by_time))])
        cursor = begin + row[1] - row[0]
        end = min(cursor, len(by_time))
        if begin < end:
            by_time[begin:end] = source_samples[row[0]:row[0] + end - begin] / 32768
    require(np.array_equal(by_time, mixed_samples), "Source/mixer samples differ on the graph timeline")
    numer, denom = unpack_from("<2I", data, 12)
    facts = diagnostic["liveKitEvidence"]["facts"]
    origin = ((mixer[0][4] - facts["capture_before_first_host_ticks"]) * numer / (1e9 * denom)
              - facts["capture_before_first_frame_offset"] / WAV_RATE)
    first_active = int(np.flatnonzero(mixed_samples)[0])
    return mixed_samples, origin, {
        "first_nonzero_in_before_seconds": origin + first_active / WAV_RATE,
        "compared_mixer_frames": len(mixed_samples),
        "transport_source_pcm_matches": True,
        "source_mixer_pcm_matches_on_graph_timeline": True,
        "silent_source_graph_gaps_frames": gaps,
    }


def decode_phone(path):
    result = subprocess.run(
        ["ffmpeg", "-nostdin", "-loglevel", "error", "-i", str(path.resolve()), "-map", "0:a:0",
         "-vn", "-ac", "1", "-ar", str(WAV_RATE), "-c:a", "pcm_s16le", "-f", "s16le", "pipe:1"],
        check=True, capture_output=True,
    )
    return np.frombuffer(result.stdout, "<i2").astype("f8") / 32768


def align(before, after, phone, ingress):
    before16, after16, phone16 = (signal.resample_poly(x, 1, 3) for x in (before, after, phone))
    b, p, y = (bandpass(x, TRACE_RATE, PHONE_BAND) for x in (before16, phone16, ingress))
    anchors = [match(b, p, win, (-min(0.5, win[0]), len(p) / TRACE_RATE - win[1]), 0.025)
               for win in PHONE_ANCHORS]
    offsets = [row["offset_seconds"] for row in anchors]
    require(all(abs(r["ncc"]) > 0.7 and abs(r["ncc"]) > r["wrong_shift_max_abs_ncc"] for r in anchors)
            and abs(offsets[1] - offsets[0]) < 0.001, "phone timing not established across both solo windows")
    midpoint = [np.mean(win) for win in PHONE_ANCHORS]
    drift = (offsets[1] - offsets[0]) / (midpoint[1] - midpoint[0])
    trace_to_before = match(y, b, PHONE_ANCHORS[0], (-0.010, 0.010), 0.005)["offset_seconds"]
    filtered = [bandpass(x, WAV_RATE, (1500, 7500)) for x in (before, after)]
    before_to_after = match(*filtered, (0.5, 3.7), (-0.040, 0.040), rate=WAV_RATE)["offset_seconds"]
    seconds = np.arange(len(before16)) / TRACE_RATE
    pre_time = seconds + trace_to_before
    phone_time = pre_time + offsets[0] + (pre_time - midpoint[0]) * drift

    def at_time(samples, clock):
        return np.interp(clock * TRACE_RATE, np.arange(len(samples)), samples)

    alignment = {
        "solo_anchors": dict(zip(("before_resident", "after_resident"), anchors)),
        "trace_to_mac_before_seconds": trace_to_before,
        "mac_before_to_after_seconds": before_to_after,
        "focus_seconds": {
            "trace": FOCUS,
            "mac_before": [x + trace_to_before for x in FOCUS],
            "mac_after": [x + trace_to_before + before_to_after for x in FOCUS],
            "phone_decoded": [float(phone_time[round(t * TRACE_RATE)]) for t in FOCUS],
        },
    }
    return (alignment, pre_time, at_time(phone16, phone_time), at_time(before16, pre_time),
            at_time(after16, pre_time + before_to_after))


def fit_phone(design, ingress, window):
    train = design[span(window)]
    matrix = np.asfortranarray(train - train.mean(axis=0))
    target = ingress[span(window)]
    covariance = dsyrk(1.0, matrix, trans=1, lower=0)
    covariance[np.diag_indices(len(covariance))] += 0.002 * covariance.diagonal().mean()
    weights = solve(covariance, dgemv(1.0, matrix, target - target.mean(), trans=1), assume_a="pos")
    return np.einsum("ij,j->i", design, weights)


def correlation(a, b):
    a, b = a - a.mean(), b - b.mean()
    return float(np.dot(a, b) / max(np.linalg.norm(a) * np.linalg.norm(b), 1e-15))


def measure_band(band, phone, stages, far):
    filtered = {name: bandpass(y, TRACE_RATE, band) for name, y in stages.items()}
    design = sliding_window_view(np.pad(bandpass(phone, TRACE_RATE, band), BLOCK), 2 * BLOCK + 1)
    ref = bandpass(far, TRACE_RATE, band)
    focus = span(FOCUS)
    samples = {name: y[focus] for name, y in filtered.items()}
    fits = []
    for train in TRAINING_WINDOWS:
        predicted = fit_phone(design, filtered["ingress"], train)
        near = predicted[focus]
        template = near - near.mean()
        energy = float(np.dot(template, template))
        require(energy > 0 and np.isfinite(predicted).all(), "invalid phone predictor")
        projected = {name: dbfs(template * (np.dot(template, y - y.mean()) / energy))
                     for name, y in samples.items()}
        offsets = [i * TRACE_RATE // 50 for i in range(-25, 26) if abs(i) >= 4]
        wrong_shift = max(abs(correlation(predicted[focus.start + offset:focus.stop + offset],
                                          samples["ingress"])) for offset in offsets)
        playout_peak = match(predicted, ref, FOCUS, PLAYOUT_OFFSETS_SECONDS, 0.006)
        fits.append({
            "training_window_seconds": train,
            "ingress_ncc": correlation(near, samples["ingress"]),
            "wrong_shift_max_abs_ncc": wrong_shift,
            "time_reversed_abs_ncc": abs(correlation(near[::-1], samples["ingress"])),
            "actual_playout_max_abs_ncc": abs(playout_peak["ncc"]),
            "actual_playout_peak_offset_seconds": playout_peak["offset_seconds"],
            "phone_correlated_level_dbfs": projected,
            "phone_correlated_suppression_delta_db": projected["suppressed"] - projected["selected"],
        })
    return {"band_hz": band, "mixed_level_dbfs": {k: dbfs(y) for k, y in samples.items()}, "fits": fits}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ("run_dir", "phone_recording", "resident_wav"):
        parser.add_argument(name, type=Path)
    args = parser.parse_args()
    run = args.run_dir.resolve()
    diagnostics = run / "diagnostics.json"
    d = json.loads(diagnostics.read_text())
    require(d["runID"].startswith(RUN_LABEL) and run.name == "run-" + d["runID"], "wrong run")
    before_file, after_file = run / "capture-before.wav", run / "capture.wav"
    PAIRED["verify"](before_file, after_file, args.resident_wav, diagnostics, {})
    evidence = d["liveKitEvidence"]
    for filename, key in (("aec3-observation.bin", "observationSHA256"),
                          ("playout-observation.bin", "playoutObservationSHA256")):
        require(PAIRED["digest"](run / filename) == evidence[key], "trace digest mismatch: " + filename)
    before, after = (PAIRED["load_wav"](x, True)[1] for x in (before_file, after_file))
    rows, epoch, record_counts = read_trace(run / "aec3-observation.bin")
    post_origin = capture_post_offset(rows, after)
    mixed, mix_origin, graph = playout_pcm(run, d)
    stages = {name: y[:15 * TRACE_RATE] for name, y in internal_pcm(rows).items()}
    timing, pre_time, phone, stages["mac_before"], stages["mac_after"] = align(
        before, after, decode_phone(args.phone_recording), stages["ingress"],
    )
    mixer16 = signal.resample_poly(mixed, 1, 3)
    far = np.interp((pre_time - mix_origin) * TRACE_RATE, np.arange(len(mixer16)), mixer16, left=0, right=0)
    selected = rows[5]
    scored = selected[(selected["begin"] >= span(FOCUS).start) & (selected["end"] <= span(FOCUS).stop)]
    decisions = Counter("E" if flag & 1 else "Y" for flag in scored["flags"])
    levels = [dbfs(samples[span(timing["focus_seconds"]["mac_" + name], WAV_RATE)])
              for name, samples in (("before", before), ("after", after))]
    checks = [measure_band(band, phone, stages, far) for band in (PHONE_BAND, (150, 5200))]
    context = {}
    for window in ((3.84, 4.02), (4.05, 4.07)):
        context[f"{window[0]}–{window[1]}"] = {
            name: dbfs(bandpass(stages[name], TRACE_RATE, PHONE_BAND)[span(window)])
            for name in ("selected", "suppressed", "mac_before", "mac_after")
        }
    changes = rows[9][(rows[9]["flags"] & (1 << 6)) != 0]
    print(json.dumps({
        "run_label": RUN_LABEL,
        "verified_mac_wavs_and_traces": True,
        "aec3_epoch": epoch,
        "capture_render_records": record_counts,
        "first_exported_capture_post_sample_16k": post_origin,
        "mac_wav_focus_dbfs": levels,
        "alignment": timing,
        "selected_suppressor_input_blocks": dict(decisions),
        "context_levels_dbfs_300_1400_hz": context,
        "internal_delay_changes": [[int(r["begin"]) / TRACE_RATE, int(r["detail"])] for r in changes],
        "bands": checks,
        "playout": graph,
    }, indent=2, allow_nan=False))


if __name__ == "__main__":
    main()
