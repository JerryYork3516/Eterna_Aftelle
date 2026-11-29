from array import array
from collections import Counter, defaultdict
from hashlib import sha256
import json
from pathlib import Path
import struct

N = 600
FRAMES = 480
NS = N * FRAMES
TRANSPORT_SIZE = 2944
HOOK_SIZE = 1928
TRACE_SIZE = 1984
RENDER_FRAME = 15
SELECTED_INPUT = 5
DELAY = 9

def digest(data):
    return sha256(data).hexdigest()

def records(path, size):
    data = Path(path).read_bytes()
    assert len(data) == N * size, (path, len(data))
    return [data[i:i+size] for i in range(0, len(data), size)]

def integer_samples(data):
    values = array("h")
    values.frombytes(data)
    return values

def float_samples(data):
    values = array("f")
    values.frombytes(data)
    return values

def onset(data):
    return next((i for i, sample in enumerate(data) if sample), None)

def diff(left, right, integer=False):
    assert len(left) == len(right)
    count = 0
    peak = 0.0
    first = None
    read = integer_samples if integer else float_samples
    for i, (a, b) in enumerate(zip(read(left), read(right))):
        d = abs(a-b)
        if d:
            count += 1
            peak = max(peak, d)
            if first is None:
                first = i
    return {"samples": len(left) // (2 if integer else 4), "different": count,
            "exact_bytes": left == right, "first_different_sample": first, "peak_delta_sf16": peak,
            "left_sha256": digest(left), "right_sha256": digest(right)}

def inspect_trace(path):
    raw = Path(path).read_bytes()
    abi, size, ncap, nrender = struct.unpack_from("<4I", raw)
    assert abi == 1 and size == TRACE_SIZE and len(raw) == 16 + size * (ncap + nrender)
    kinds = defaultdict(list)
    all_rows = []
    for pos in range(16, len(raw), size):
        start, end, epoch, host, detail, kind, flags, rate, count, band, channel = struct.unpack_from(
            "<qqQqq6I", raw, pos)
        payload = raw[pos+64:pos+64+count*4]
        semantic = (start, end, epoch, detail, kind, flags, rate, count, band, channel, payload)
        kinds[kind].append(semantic)
        all_rows.append(semantic)
    assert not kinds[17] and not kinds[18]
    assert all(end-start == 160 and rate == 16000 and count == 160 and channel == 0
               for start, end, _, _, _, _, rate, count, _, channel, _ in kinds[RENDER_FRAME])
    rf = kinds[RENDER_FRAME]
    assert Counter(r[8] for r in rf) == {0: N, 1: N-1}
    for bandwidth in (0, 1):
        rows = [r for r in rf if r[8] == bandwidth]
        assert rows[0][0] == 0
        assert all(p[1] == q[0] if p[2] == q[2] else q[0] == 0
                   for p,q in zip(rows, rows[1:]))
    delay_flags = Counter()
    for mask, name in ((4, "render_not_ready"), (8, "startup_reset"),
                       (16, "overrun"), (32, "underrun"), (64, "delay_changed"),
                       (128, "clock_drift"), (256, "delay_valid"), (8192, "external_delay")):
        delay_flags[name] = sum(bool(row[5] & mask) for row in kinds[DELAY])
    selected = kinds[SELECTED_INPUT]
    selected_e = sum(bool(row[5] & 1) for row in selected)
    delays = Counter(r[3] for r in kinds[DELAY] if r[5] & 256)
    return kinds, all_rows, {"capture_records": ncap, "render_records": nrender,
        "sha256": digest(raw), "counts_by_kind": {str(k): len(v) for k,v in sorted(kinds.items()) if v},
        "delay_flags_by_block": dict(delay_flags), "valid_delay_detail_histogram": dict(delays),
        "E_blocks": selected_e, "Y_blocks": len(selected)-selected_e,
        "render_reset_events": len(kinds[17]), "render_queue_events": len(kinds[18]),
        "render_frames_sha256": digest(b"".join(r[-1] for r in rf))}

def format_hook(path):
    data = []
    formats = Counter()
    info = []
    for row in records(path, HOOK_SIZE):
        rate, count = struct.unpack_from("<II", row)
        assert rate == count * 100 and 0 < count <= FRAMES
        formats[str(rate)] += 1
        info.append((rate, count))
        data.append(row[8:8+count*4])
    return info, data, dict(formats)

def input_metadata(rows):
    result = []
    for row in rows:
        result.append(struct.unpack_from("<qq10Iq", row))
    return result

def arm(name):
    name = "final-" + name
    transport = records(name + ".transport.bin", TRANSPORT_SIZE)
    meta = input_metadata(transport)
    assert [row[-1] for row in meta] == [1200000000 + n*10000 for n in range(N)]
    assert all(row[3:5] == (48000, 480) for row in meta)
    decoded = b"".join(row[64:1024] for row in transport)
    mixed = b"".join(row[1024:1984] for row in transport)
    played = b"".join(row[1984:2944] for row in transport)
    pre_in = format_hook(name + ".pre-in.bin")
    pre_out = format_hook(name + ".pre-out.bin")
    post = format_hook(name + ".post.bin")
    assert pre_in[0] == pre_out[0]
    kinds, all_rows, trace_stats = inspect_trace(name + ".trace.bin")
    return {
        "pcm": {"decoded": decoded, "mixed": mixed, "handoff": played,
                "pre_in": b"".join(pre_in[1]), "pre_out": b"".join(pre_out[1]),
                "post": b"".join(post[1]), "aec3_render": b"".join(r[-1] for r in kinds[RENDER_FRAME])},
        "formats": {"mixer": {"48000": N}, "render_pre": pre_out[2],
                    "aec3_render_band0": {"16000": N}, "aec3_render_band1": {"16000": N-1},
                    "capture_post": post[2]},
        "rows": meta, "trace": trace_stats, "semantic_trace": all_rows, "kinds": kinds,
        "render_frames": pre_out[1]
    }

a, b, lost = map(arm, ("receive", "inject", "shifted"))
assert a["formats"] == b["formats"] == lost["formats"]
far = Path("fixture.far.s16").read_bytes()
mic = Path("fixture.in.s16").read_bytes()
assert len(far) == len(mic) == NS*2

a_rows = a["rows"]
assert all(row[7:9] == (48000, 480) for row in a_rows)
assert all(row[10] == 1620000+i*FRAMES and row[11] == 300+i for i,row in enumerate(a_rows))
assert all(row[7:12] == (0,0,0,0,0) for row in b["rows"])
assert a["pcm"]["pre_in"] == a["pcm"]["pre_out"]
assert not any(b["pcm"]["mixed"])
assert a["pcm"]["decoded"] == a["pcm"]["mixed"]

eq = {stage:diff(a["pcm"][stage], b["pcm"][stage], stage=="handoff")
      for stage in ("pre_out", "aec3_render", "handoff", "post")}
assert all(x["exact_bytes"] for x in eq.values())
assert a["semantic_trace"] == b["semantic_trace"]
negative = {stage:diff(a["pcm"][stage], lost["pcm"][stage], stage=="handoff")
      for stage in ("pre_out", "aec3_render", "handoff", "post")}
assert all(value["different"] for value in negative.values())
assert a["semantic_trace"] != lost["semantic_trace"]
assert all(lost["render_frames"][i] == a["render_frames"][i-3] for i in range(103, N))
assert all(lost["render_frames"][i] == a["render_frames"][i] for i in range(100))
assert all(not any(lost["render_frames"][i]) for i in range(100,103))

def fmt_timeline(row):
    values = [r[row] for r in a_rows]
    return {"first": values[0], "last": values[-1],
            "step_histogram": dict(Counter(v-p for p,v in zip(values, values[1:]))),
            "min": min(values), "max":max(values)}

offset = a_rows[110][10] - a_rows[110][9]
assert offset == 990
assert all(row[10] - row[9] == offset for row in a_rows[48:])
stable_first = 100 * FRAMES
stable_last = NS - offset
aligned = diff(far[stable_first*2:stable_last*2],
               a["pcm"]["decoded"][(stable_first+offset)*2:(stable_last+offset)*2], True)
assert aligned["exact_bytes"]

report = {
    "status": "PASS_LIMITED",
    "coverage": "native in-memory RTP/NetEq receive versus render-pre replay; real Room and physical devices are unexercised",
    "fixed": {"swift_revision": "1f69f1d77c683a7f46dce653b891edf00660bfc3",
              "livekit_webrtc": "150.7871.08", "webrtc_revision": "7c1a802ab4e0d74f28ee997678346b3e753ef42a",
              "framework_sha256": digest(Path("LiveKitWebRTC.framework/LiveKitWebRTC").read_bytes())},
    "driver": {"blocks_all_arms": N, "block_interval_us": 10000,
        "capture_delay_ms": 40, "near_fixture_sha256": digest(mic), "far_fixture_sha256": digest(far),
        "device_runs": 0, "room_connections": 0, "capture_and_playout_channels": 1},
    "rate_histogram_10ms_blocks": a["formats"],
    "receive_route": {
        "decoded_to_mixer_exact_bytes": True, "decoded_pcm_sha256": digest(a["pcm"]["decoded"]),
        "decoded_at_same_index_as_fixture": diff(far, a["pcm"]["decoded"], True),
        "far_fixture_first_nonzero_at_48k": onset(integer_samples(far)),
        "decoded_first_nonzero_at_48k": onset(integer_samples(a["pcm"]["decoded"])),
        "mixer_elapsed_ms": fmt_timeline(0), "decoded_rtp_timestamp": fmt_timeline(9),
        "decode_minus_sent_rtp_samples": dict(Counter(r[9]-r[10] for r in a_rows)),
        "decoded_minus_sent_rtp_start_of_signal": -offset,
        "stable_signal_delay_ms": offset * 1000.0 / 48000,
        "stable_offset_corrected_source_vs_decoded": aligned,
        "av_ntp_ms_observed": sorted(set(r[1] for r in a_rows)),
        "mixed_frames_marked_muted": sum(r[5] for r in a_rows),
    },
    "inject_route": {
        "mixer_elapsed_values": sorted(set(r[0] for r in b["rows"])),
        "ntp_ms_observed": sorted(set(r[1] for r in b["rows"])),
        "mixed_frames_marked_muted": sum(r[5] for r in b["rows"]),
    },
    "paired_comparison": eq,
    "trace_semantic_equal_excluding_host_ns": True,
    "trace_records_receive": a["trace"],
    "trace_records_inject": b["trace"],
    "negative_control_shift_ms": 30,
    "negative_control": negative,
    "negative_control_trace": lost["trace"],
}
with Path("evidence.json").open("x") as output:
    json.dump(report, output, indent=2, sort_keys=True)
    output.write("\n")
print(json.dumps(report, indent=2, sort_keys=True))
