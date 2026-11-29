#!/usr/bin/env python3
"""Run the fixed-version AEC3 digital comparison in the manual ADM graph."""

import argparse
from collections import defaultdict
import hashlib
import json
import math
import os
from pathlib import Path
import re
import struct
import subprocess
import sys
from typing import NamedTuple


HERE = Path(__file__).resolve().parent
RELEASE = "150.7871.08"
PUBLISHED_SHA = "ec5bfaeb84447ae7556cd0614da9d94a3f109705b99d024db5a1464390d18085"
REVISION = "7c1a802ab4e0d74f28ee997678346b3e753ef42a"
BUILDER_REVISION = "0d1a5f8344c05bf0cf92efd313edcf3f4caf398c"
RATE = 48000
FRAMES = 630 * RATE // 100
TRIALS = ("matched", "shifted")
ROLLBACK_CASES = ("reject_config", "reject_graph", "cancel")
# Each FloatS16 unit is one integer PCM16 quantization step. This fixed
# cross-build bound allows one adjacent rounding value. Same-build is bit exact.
CROSS_BUILD_MAX_ERROR = 1.0
PHASES = {"near": (0.35, 0.85), "far": (1.35, 2.65), "double": (3.2, 4.7), "recovery": (5.7, 6.0)}
TRACE_ABI = 1
TRACE_RECORD_BYTES = 1984
TRACE_HEADER = struct.Struct("<4I")
TRACE_PREFIX = struct.Struct("<qqQqq6I")

# The serialized identifiers follow Trace.h. Include only the boundaries
# needed by this validator and retain unknowns as validation failures.
TRACE_INIT = 1
TRACE_INPUT_FRAME = 2
TRACE_INPUT_BLOCK = 3
TRACE_LINEAR_BLOCK = 4
TRACE_SELECTED_INPUT = 5
TRACE_SELECTED_FFT = 6
TRACE_SUPPRESSED_BLOCK = 7
TRACE_ALIGNED_RENDER = 8
TRACE_DELAY = 9
TRACE_LINEAR_FRAME = 10
TRACE_OUTPUT_FRAME = 11
TRACE_PRE_POST_FILTER = 12
TRACE_CAPTURE_POST_INPUT = 13
TRACE_CAPTURE_POST_OUTPUT = 14
TRACE_RENDER_FRAME = 15
TRACE_RENDER_BLOCK = 16
TRACE_RENDER_RESET = 17
TRACE_RENDER_QUEUE = 18
TRACE_SELECTED_E = 1
TRACE_SUPPRESSION_APPLIED = 2
TRACE_RENDER_NOT_READY = 4
TRACE_DELAY_VALID = 256
TRACE_POST_FILTER_PRESENT = 512
TRACE_LINEAR_ENABLED = 4096


class Record(NamedTuple):
    epoch: int
    begin: int
    end: int
    flags: int
    rate: int
    host_ns: int
    detail: int
    data: memoryview


def check_stitch(blocks, frames, skipped):
    # The framer starts with one block of zero padding. Compare the exact
    # samples transported into each frame, including partial block overlaps.
    block_at = {record.begin: record.data for record in blocks}
    zero = bytes(64 * 4)
    for frame in frames:
        require(len(frame.data) == 160 * 4 and frame.rate == 16000, "malformed 16 kHz frame")
        cursor = frame.begin
        pieces = []
        while cursor < frame.end:
            block_start = cursor // 64 * 64
            source = block_at.get(block_start)
            if source is None and (block_start == -64 or block_start in skipped):
                source = zero
            require(source is not None, "frame overlaps an unrecorded 4 ms block")
            end = min(frame.end, block_start + 64)
            pieces.append(source[(cursor - block_start) * 4:(end - block_start) * 4])
            cursor = end
        require(b"".join(pieces) == frame.data, "framed output differs from the recorded 4 ms blocks")


def check_trace(path, captured_bytes):
    storage = path.read_bytes()
    require(len(storage) >= TRACE_HEADER.size, "missing drained observation header")
    abi, size, capture_count, render_count = TRACE_HEADER.unpack_from(storage)
    require(abi == TRACE_ABI and size == TRACE_RECORD_BYTES and capture_count <= 40000 and render_count <= 5000 and
            len(storage) == TRACE_HEADER.size + (capture_count + render_count) * size,
            "invalid observation ABI or record count")
    kinds = defaultdict(list)
    for index in range(capture_count + render_count):
        at = TRACE_HEADER.size + size * index
        begin, end, epoch, host_ns, detail, kind, flags, rate, count, band, channel = TRACE_PREFIX.unpack_from(storage, at)
        require(TRACE_INIT <= kind <= TRACE_RENDER_QUEUE and count <= 480 and begin <= end and begin >= -64,
                "invalid observation record")
        start = at + TRACE_PREFIX.size
        data = memoryview(storage)[start:start + 4 * count]
        require(all(math.isfinite(sample[0]) for sample in struct.iter_unpack("<f", data)), "nonfinite observation")
        if channel == 0 and band == 0:
            kinds[kind].append(Record(epoch, begin, end, flags, rate, host_ns, detail, data))
    expected_blocks, partial = divmod(len(captured_bytes), 4 * RATE // 100)
    require(expected_blocks and not partial, "invalid independent capture-post size")
    epochs = defaultdict(int)
    for record in kinds[TRACE_CAPTURE_POST_OUTPUT]:
        epochs[record.epoch] += 1
    require(len(epochs) == 1, "capture-post is missing or crosses APM initialization epochs")
    epoch = next(iter(epochs))
    for kind in kinds:
        kinds[kind] = [record for record in kinds[kind] if record.epoch == epoch]
    counts = {kind: len(records) for kind, records in kinds.items()}
    for required in (TRACE_INIT, TRACE_INPUT_FRAME, TRACE_INPUT_BLOCK, TRACE_LINEAR_BLOCK,
                     TRACE_SELECTED_INPUT, TRACE_SELECTED_FFT, TRACE_SUPPRESSED_BLOCK, TRACE_ALIGNED_RENDER,
                     TRACE_DELAY, TRACE_LINEAR_FRAME, TRACE_OUTPUT_FRAME, TRACE_PRE_POST_FILTER, TRACE_CAPTURE_POST_INPUT,
                     TRACE_CAPTURE_POST_OUTPUT, TRACE_RENDER_FRAME, TRACE_RENDER_BLOCK):
        require(counts.get(required, 0) > 0, f"missing observation boundary {required}")

    def intervals(records, width):
        pairs = [(r.begin, r.end) for r in records]
        require(all(end - begin == width for begin, end in pairs), "unexpected observation span")
        require(len(pairs) == len(set(pairs)), "duplicate sample intervals")
        return pairs

    post = kinds[TRACE_CAPTURE_POST_OUTPUT]
    post_intervals = intervals(post, 160)
    require(len(post) >= expected_blocks and all(r.rate == RATE and len(r.data) == 4 * RATE // 100 for r in post),
            "incomplete 48 kHz capture-post sequence")
    require(post_intervals[0] == (-64, 96), "capture-post sequence has no initial framer padding")
    require(all(a[1] == b[0] for a, b in zip(post_intervals, post_intervals[1:])), "capture-post interval gap")
    require(b"".join(r.data for r in post[:expected_blocks]) == captured_bytes,
            "capture-post witness does not match independent callback sample bits")
    for kind in (TRACE_LINEAR_FRAME, TRACE_OUTPUT_FRAME, TRACE_PRE_POST_FILTER, TRACE_CAPTURE_POST_INPUT):
        require(post_intervals == intervals(kinds[kind], 160), "capture frame boundaries not paired")
    require(intervals(kinds[TRACE_INPUT_FRAME], 160) == [(start + 64, end + 64) for start, end in post_intervals],
            "AEC3 ingress frame lacks fixed framer offset")
    require(kinds[TRACE_INIT][-1].flags & TRACE_LINEAR_ENABLED, "native init did not enable linear output")
    for before, after in zip(kinds[TRACE_PRE_POST_FILTER], kinds[TRACE_CAPTURE_POST_INPUT]):
        require((before.flags & TRACE_POST_FILTER_PRESENT) == (after.flags & TRACE_POST_FILTER_PRESENT),
                "inconsistent post-filter state")
        if not before.flags & TRACE_POST_FILTER_PRESENT:
            require(before.data == after.data, "capture changed across absent post-filter")
    linear = intervals(kinds[TRACE_LINEAR_BLOCK], 64)
    selected = intervals(kinds[TRACE_SELECTED_INPUT], 64)
    suppressed = intervals(kinds[TRACE_SUPPRESSED_BLOCK], 64)
    require(selected == intervals(kinds[TRACE_ALIGNED_RENDER], 64), "suppression/reference blocks not paired")
    require(intervals(kinds[TRACE_SELECTED_FFT], 128) == [(a - 64, b) for a, b in selected],
            "suppression FFT does not cover the previous and current 4 ms blocks")
    raw = {r.begin: r for r in kinds[TRACE_INPUT_BLOCK]}
    raw_intervals = intervals(kinds[TRACE_INPUT_BLOCK], 64)
    require(linear == selected == suppressed and set(selected) <= set(raw_intervals),
            "capture AEC3 block intervals not paired")
    require(intervals(kinds[TRACE_DELAY], 64) == raw_intervals, "delay/capture intervals not paired")
    require(all(a[1] == b[0] for a, b in zip(selected, selected[1:])), "capture block interval gap")
    for candidate, chosen, fft, output in zip(kinds[TRACE_LINEAR_BLOCK], kinds[TRACE_SELECTED_INPUT],
                                             kinds[TRACE_SELECTED_FFT], kinds[TRACE_SUPPRESSED_BLOCK]):
        require(chosen.flags == output.flags == fft.flags and chosen.flags & TRACE_SUPPRESSION_APPLIED and
                all(r.rate == 16000 and len(r.data) == 64 * 4 for r in (candidate, chosen, output)) and
                len(fft.data) == 130 * 4 and fft.detail == chosen.begin and output.detail == chosen.begin - 64,
                "malformed actual suppressor boundaries or synthesis delay")
        selected_source = candidate if chosen.flags & TRACE_SELECTED_E else raw[chosen.begin]
        require(chosen.data == selected_source.data, "recorded E/Y choice differs from selected time-domain input")
    skipped = {r.begin for r in kinds[TRACE_DELAY] if r.flags & TRACE_RENDER_NOT_READY}
    check_stitch(kinds[TRACE_LINEAR_BLOCK], kinds[TRACE_LINEAR_FRAME], skipped)
    # A render-not-ready block does not invoke the suppressor. Its direct
    # capture samples, if any, still advance the SDK output framer.
    before_output = [raw[b] for b in skipped]
    check_stitch([*before_output, *kinds[TRACE_SUPPRESSED_BLOCK]], kinds[TRACE_OUTPUT_FRAME], set())
    for kind, width in ((TRACE_RENDER_FRAME, 160), (TRACE_RENDER_BLOCK, 64)):
        require(all(r.rate == 16000 and len(r.data) == width * 4 for r in kinds[kind]), "malformed actual render PCM")
    render_frame_intervals = intervals(kinds[TRACE_RENDER_FRAME], 160)
    require(all(a[1] == b[0] for a, b in zip(render_frame_intervals, render_frame_intervals[1:])),
            "actual render frame sequence has gaps")
    require(render_frame_intervals[0][0] == 0 and not kinds[TRACE_RENDER_QUEUE] and not kinds[TRACE_RENDER_RESET],
            "manual render timeline had a queue drop or reset")
    render_frames = b"".join(record.data for record in kinds[TRACE_RENDER_FRAME])
    render_blocks = kinds[TRACE_RENDER_BLOCK]
    render_intervals = intervals(render_blocks, 64)
    require(render_intervals[0][0] == 0 and
            all(a[1] == b[0] for a, b in zip(render_intervals, render_intervals[1:])), "actual render block sequence has gaps")
    require(all(record.data == render_frames[record.begin * 4:record.end * 4] for record in render_blocks),
            "actual render block samples do not correspond to render frame intervals")
    choices = {name: sum(bool(r.flags & TRACE_SELECTED_E) == selected_e for r in kinds[TRACE_SELECTED_INPUT])
               for name, selected_e in (("E", True), ("Y", False))}
    delays = [r.detail for r in kinds[TRACE_DELAY] if r.flags & TRACE_DELAY_VALID]
    host_counts = {name: sum(r.host_ns > 0 for r in kinds[kind]) for name, kind in
                   (("capture", TRACE_INPUT_FRAME), ("render", TRACE_RENDER_FRAME))}
    render_nonzero = next((r.begin for r in kinds[TRACE_RENDER_FRAME] if any(r.data.cast("f"))), None)
    require(render_nonzero is not None, "actual AEC3 render input has no signal")
    return {"sha256": sha256(path), "capture_records": capture_count, "render_records": render_count,
            "epoch": epoch, "counts_by_kind": {str(kind): count for kind, count in counts.items()},
            "suppression_selection": choices, "frames_with_host_ns": host_counts,
            "delay_blocks_range": [min(delays), max(delays)] if delays else None,
            "render_queue_drops": counts.get(TRACE_RENDER_QUEUE, 0), "first_nonzero_render_frame_16k": render_nonzero}


def sha256(path):
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for block in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(block)
    return digest.hexdigest()


def fixture_hash():
    digest = hashlib.sha256()
    for path in (HERE / "OfflineProbe.mm", HERE / "ObservationCapture.h", HERE / "Trace.h",
                 HERE.parent / "Probe.mm", HERE.parent / "ProbeSupport.mm"):
        digest.update(path.name.encode() + b"\0" + bytes.fromhex(sha256(path)))
    return digest.hexdigest()


def require(condition, message):
    if not condition:
        raise ValueError(message)


def pcm(path):
    data = path.read_bytes()
    require(len(data) == FRAMES * 4, "wrong Float32 frame count")
    samples = tuple(sample[0] for sample in struct.iter_unpack("<f", data))
    require(all(math.isfinite(s) and -32768 <= s <= 32767 for s in samples), "invalid FloatS16 sample")
    return data, samples


def rms(samples, seconds):
    start, end = (round(t * RATE) for t in seconds)
    return math.sqrt(math.fsum(s * s for s in samples[start:end]) / (end - start))


def provenance(filename, framework, sdk_sha):
    require(filename is not None, "rebuilt SDK requires --provenance build-manifest.txt")
    filename = filename.resolve(strict=True)
    require(filename.parent == framework.parent, "build manifest must describe the selected framework directory")
    facts = dict(line.split("=", 1) for line in filename.read_text().splitlines() if "=" in line)
    require(facts.get("release") == RELEASE and facts.get("webrtc_revision") == REVISION and
            facts.get("builder_revision") == BUILDER_REVISION and facts.get("framework_sha256") == sdk_sha and
            facts.get("variant") in ("baseline", "observed"), "rebuilt SDK provenance mismatch")
    require(sdk_sha != PUBLISHED_SHA and sha256(filename.parent / "args.gn") == facts.get("gn_args_sha256"),
            "rebuilt SDK binary or GN provenance mismatch")
    if facts["variant"] == "observed":
        require(sha256(filename.parent / "aftelle-observation.patch") == facts.get("observation_patch_sha256"),
                "rebuilt observed SDK patch provenance mismatch")
    facts["manifest_sha256"] = sha256(filename)
    return facts


def run(args):
    require(sys.platform == "darwin", "the SDK probe requires macOS")
    framework = args.framework.resolve(strict=True)
    require(framework.name == "LiveKitWebRTC.framework", "expected a single framework from the macOS slice")
    library = framework / "LiveKitWebRTC"
    sdk_sha = sha256(library)
    if args.kind == "published":
        require(sdk_sha == PUBLISHED_SHA, "published macOS SDK image SHA mismatch")
        require(not args.provenance and not args.observe, "published SDK has no observation API or build manifest")
        build = {"variant": "published"}
    else:
        build = provenance(args.provenance, framework, sdk_sha)
        require(not args.observe or build["variant"] == "observed", "baseline has no observation API")

    out = args.output.resolve()
    out.mkdir(mode=0o700)
    helper = out / "offline-probe"
    compiler_flags = ["-std=c++17", "-mmacosx-version-min=13.0", "-O2", "-Wall", "-Wextra", "-Werror",
                      "-Wno-unused-parameter", "-fobjc-arc"]
    command = ["xcrun", "--sdk", "macosx", "clang++", *compiler_flags,
               "-F", str(framework.parent), "-Xlinker", "-rpath", "-Xlinker", str(framework.parent),
               "-framework", "LiveKitWebRTC", "-framework", "AVFoundation", "-framework", "Foundation",
               str(HERE.parent / "ProbeSupport.mm"), str(HERE / "OfflineProbe.mm"), "-o", str(helper)]
    subprocess.run(command, check=True)
    evidence = {"schema_version": 1, "release": RELEASE, "webrtc_revision": REVISION, "fixture_sha256": fixture_hash(),
                "framework_sha256": sdk_sha, "helper_sha256": sha256(helper), "kind": args.kind,
                "observation": "on" if args.observe else "off", "compiler_flags": compiler_flags,
                "sample_rate_hz": RATE, "frames": FRAMES, "device_io_attempted": 0, "arms": {},
                "framework_build": build, "explicit_field_trial_overrides": []}
    sandbox = ["/usr/bin/sandbox-exec", "-p", "(version 1) (allow default) (deny network*)"]
    environment = {key: value for key, value in os.environ.items() if not key.startswith("DYLD_")}
    for name in (*ROLLBACK_CASES, *TRIALS):
        output = out / (name + ".f32le")
        trace = out / (name + ".trace")
        with (out / (name + ".log")).open("xb") as log:
            subprocess.run([*sandbox, str(helper), str(library), name, str(output), str(trace) if args.observe else "-"],
                           stdout=log, stderr=subprocess.STDOUT, env=environment, check=True, timeout=20)
        line = (out / (name + ".log")).read_text()
        if name in TRIALS:
            require(re.search(r"^manual_rendering=1 capture_frames=302400 render_blocks=\d+ render_rate_hz=32000 "
                              r"engine_release=1 callback_counts_stable=1 device_io_attempted=0$", line, re.M),
                    "missing 48 kHz capture and 32 kHz render witness")
            data, samples = pcm(output)
            evidence["arms"][name] = {"sha256": sha256(output), "rms_float_s16": {
                phase: rms(samples, window) for phase, window in PHASES.items()}}
            if args.observe:
                evidence["arms"][name]["trace"] = check_trace(trace, data)
        else:
            require(not output.exists() and not trace.exists(), "aborted case unexpectedly exported evidence")
            if name == "reject_config":
                require("case=reject_config mismatch_rejected=1 adm_started=0" in line, "rejected APM was started")
            elif name == "reject_graph":
                require("case=reject_graph adm_start=-7701 graph_create=1 graph_release=1" in line,
                        "rejected graph was not released")
            else:
                canceled = re.search(r"^manual_rendering=1 capture_frames=(\d+) .* engine_release=1 "
                                     r"callback_counts_stable=1 device_io_attempted=0$", line, re.M)
                require(canceled and 14400 <= int(canceled[1]) < FRAMES, "early cancel did not stop and release")
            if args.observe:
                drained = re.search(r"^observed_capture_records=(\d+) observed_render_records=(\d+) "
                                    r"capture_dropped=0 render_dropped=0$", line, re.M)
                require(drained, "aborted observation did not drain")
                check = {"capture_records": int(drained[1]), "render_records": int(drained[2])}
                if name.startswith("reject_"):
                    require(check["render_records"] == 0, "rejected observation recorded render frames")
                evidence["arms"][name] = check
                continue
            evidence["arms"][name] = {"passed": True}
    require(evidence["arms"]["matched"]["sha256"] != evidence["arms"]["shifted"]["sha256"],
            "a deliberate reference shift had no digital effect")
    if args.observe:
        matched = evidence["arms"]["matched"]["trace"]["first_nonzero_render_frame_16k"]
        shifted = evidence["arms"]["shifted"]["trace"]["first_nonzero_render_frame_16k"]
        require(shifted - matched == 4800, "actual AEC3 render trace did not shift by 300 ms")
    (out / "result.json").write_text(json.dumps(evidence, indent=2, sort_keys=True) + "\n")
    print(json.dumps(evidence, indent=2, sort_keys=True))


def compare(args):
    left = json.loads((args.left / "result.json").read_text())
    right = json.loads((args.right / "result.json").read_text())
    for key in ("schema_version", "release", "webrtc_revision", "fixture_sha256", "sample_rate_hz", "frames",
                "device_io_attempted", "explicit_field_trial_overrides"):
        require(left[key] == right[key], f"different {key}")
    require(left["schema_version"] == 1 and left["release"] == RELEASE and left["webrtc_revision"] == REVISION and
            left["sample_rate_hz"] == RATE and left["frames"] == FRAMES and left["device_io_attempted"] == 0,
            "unexpected result identity")
    identities = tuple((result["framework_build"]["variant"], result["observation"]) for result in (left, right))
    if args.mode == "cross-build":
        require(identities == (("published", "off"), ("baseline", "off")) and
                left["framework_sha256"] == PUBLISHED_SHA and right["framework_sha256"] != PUBLISHED_SHA,
                "cross-build comparison requires published off and rebuilt baseline off")
    elif args.mode == "baseline-observation":
        require(identities == (("baseline", "off"), ("observed", "on")),
                "baseline-observation comparison requires rebuilt baseline off and observed on")
        for key in ("gn_args_sha256", "deps_sha256", "builder_revision", "depot_tools_revision"):
            require(left["framework_build"][key] == right["framework_build"][key], f"build changed {key}")
    else:
        require(left["framework_sha256"] == right["framework_sha256"], "different binaries in same-build comparison")
        if args.mode == "observation":
            require(identities == (("observed", "off"), ("observed", "on")), "comparison requires observed off and on")
        else:
            require(identities[0] == identities[1], "repeat comparison requires identical modes")
    limit = CROSS_BUILD_MAX_ERROR if args.mode in ("cross-build", "baseline-observation") else 0
    summaries = {}
    for name in TRIALS:
        paths = (args.left / (name + ".f32le"), args.right / (name + ".f32le"))
        for filename, result in zip(paths, (left, right)):
            require(sha256(filename) == result["arms"][name]["sha256"], "capture digest mismatch")
        left_bytes, a = pcm(paths[0])
        right_bytes, b = pcm(paths[1])
        if args.mode in ("observation", "baseline-observation"):
            require(check_trace(args.right / (name + ".trace"), right_bytes) == right["arms"][name]["trace"],
                    "observation digest or metadata mismatch")
        max_error = max(abs(x - y) for x, y in zip(a, b))
        summaries[name] = {"bit_equal": left_bytes == right_bytes, "max_error_float_s16": max_error}
    passed = all(result["max_error_float_s16"] <= limit and (limit != 0 or result["bit_equal"])
                 for result in summaries.values())
    print(json.dumps({"mode": args.mode, "max_allowed_float_s16": limit, "arms": summaries, "passed": passed}, indent=2))
    return 0 if passed else 1


def main():
    os.umask(0o077)
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    runner = commands.add_parser("run")
    runner.add_argument("framework", type=Path)
    runner.add_argument("output", type=Path)
    runner.add_argument("--kind", choices=("published", "rebuilt"), required=True)
    runner.add_argument("--provenance", type=Path)
    runner.add_argument("--observe", action="store_true")
    comparer = commands.add_parser("compare")
    comparer.add_argument("mode", choices=("repeat", "cross-build", "baseline-observation", "observation"))
    comparer.add_argument("left", type=Path)
    comparer.add_argument("right", type=Path)
    args = parser.parse_args()
    try:
        if args.command == "run":
            run(args)
            return 0
        return compare(args)
    except (OSError, ValueError, KeyError, subprocess.SubprocessError) as exc:
        print(f"offline comparison failed: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
