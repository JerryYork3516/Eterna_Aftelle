"""Validate the synthetic manual graph. Real-device equivalence needs its own alignment."""

from array import array
from collections import Counter
from hashlib import sha256
import json
import math
from pathlib import Path
from struct import Struct, unpack_from
import sys
from uuid import UUID


RECORD = Struct("<QQQQQdQQq6I")
POINTS = ("transport", "source", "mixer")
FIXTURE_FRAMES = 15 * 48000
FIXTURE_RUN_ID = "19C93D77-B459-4AC5-8003-FDE6EF438615"


def read_playout(raw, run_id):
    assert len(raw) >= 80
    magic, abi, width, numer, denom = unpack_from("<5I", raw)
    assert (magic, abi, width) == (0x4C504641, 1, RECORD.size)
    assert numer and denom
    assert raw[20:56].decode() == run_id and UUID(run_id)
    result = {}
    offset = 80
    for i, point in enumerate(POINTS):
        count, length = unpack_from("<2I", raw, 56 + 8 * i)
        assert 0 < count <= 16384 and 0 < length <= 6 * 1024 * 1024
        assert offset + RECORD.size * count + length <= len(raw)
        records = [RECORD.unpack_from(raw, offset + j * RECORD.size) for j in range(count)]
        offset += RECORD.size * count
        samples = raw[offset:offset + length]
        offset += length
        cursor, byte_cursor, previous_ticks = 0, 0, 0
        for record in records:
            begin, end, pcm_offset, ticks, host_ticks, sample_time, parent, epoch, aec_begin = record[:9]
            graph_epoch, flags, rate, channels, representation, interleaved = record[9:]
            assert graph_epoch == 1 and record[11:] == records[0][11:]
            assert begin == cursor and end > begin and pcm_offset == byte_cursor
            assert ticks >= previous_ticks and ticks > 0
            assert 8000 <= rate <= 192000 and 1 <= channels <= 8 and interleaved in (0, 1)
            assert representation in (1, 2, 3)
            assert bool(flags & 1) == bool(host_ticks) and (flags & 2 == 0 or math.isfinite(sample_time))
            if point == "transport":
                assert flags == 4 and parent > 0 and epoch > 0 and aec_begin >= 0
                assert (end - begin) * 100 == rate
            else:
                assert flags in (1, 2, 3) and epoch == 0 and aec_begin == 0
                assert bool(parent) == (point == "source")
            cursor = end
            byte_cursor += (end - begin) * channels * (2 if representation == 1 else 4)
            previous_ticks = ticks
        assert byte_cursor == length
        result[point] = records, samples
    assert offset == len(raw)
    return result


def aec_records(filename):
    raw = filename.read_bytes()
    abi, width, capture, render = unpack_from("<4I", raw)
    assert abi == 1 and width == 1984 and len(raw) == 16 + (capture + render) * width
    # Host times are evidence of distinct calls and differ between processes.
    semantic = sha256()
    for i in range(16, len(raw), width):
        semantic.update(raw[i:i+24])
        semantic.update(raw[i+32:i+width])
    referenced = set()
    for i in range(16 + capture * width, len(raw), width):
        aec_begin, end, epoch, _, _, kind, _, rate, count, band, ch = unpack_from("<qqQqq6I", raw, i)
        if kind == 15 and band == ch == 0:
            assert end - aec_begin == count == 160 and rate == 16000
            assert (epoch, aec_begin) not in referenced
            referenced.add((epoch, aec_begin))
    return semantic.hexdigest(), referenced


def reject_incomplete(raw):
    # Missing payload and duplicate source interval each invalidate the complete archive.
    cases = [raw[:-1]]
    changed = bytearray(raw)
    transport_rows, transport_bytes = unpack_from("<2I", raw, 56)
    second_source = 80 + transport_rows * RECORD.size + transport_bytes + RECORD.size
    changed[second_source:second_source + 8] = bytes(8)
    cases.append(changed)
    for case in cases:
        try:
            read_playout(case, FIXTURE_RUN_ID)
        except AssertionError:
            continue
        raise AssertionError("incomplete or duplicate coverage was accepted")


def verify(off, on):
    mixed = Path(on + ".mixed.f32").read_bytes()
    capture = Path(on + ".capture.f32").read_bytes()
    assert len(mixed) == len(capture) == FIXTURE_FRAMES * 4
    assert Path(off + ".mixed.f32").read_bytes() == mixed
    assert Path(off + ".capture.f32").read_bytes() == capture
    assert not Path(off + ".playout.bin").exists()
    aec_on, referenced = aec_records(Path(on + ".aec.bin"))
    aec_off, _ = aec_records(Path(off + ".aec.bin"))
    assert aec_on == aec_off

    raw = Path(on + ".playout.bin").read_bytes()
    lanes = read_playout(raw, FIXTURE_RUN_ID)
    reject_incomplete(raw)
    transport, returned = lanes["transport"]
    source, submitted = lanes["source"]
    mixer, tapped = lanes["mixer"]
    assert transport[0][11:] == source[0][11:] == (48000, 1, 1, 1)
    assert mixer[0][11:] == (48000, 2, 3, 0)
    assert all(rows[-1][1] == FIXTURE_FRAMES for rows, _ in lanes.values())
    assert {(record[7], record[8]) for record in transport} == referenced
    assert len(transport) == len(referenced)
    assert all(record[6] == index + 1 for index, record in enumerate(source))
    assert all(record[5] == record[0] and record[10] == 2 for record in [*source, *mixer])
    assert len({record[1] - record[0] for record in source}) > 2
    assert returned == submitted and any(returned)
    for row in transport:
        callback = source[row[6] - 1]
        assert callback[3] <= row[3] and callback[1] > row[0]
    # The actual manual mixer presents two planar Float32 copies of the mono input.
    native = array("h")
    native.frombytes(submitted)
    mono = array("f", (sample / 32768 for sample in native)).tobytes()
    assert mono == mixed
    for begin, end, offset, *_ in mixer:
        nbytes = (end - begin) * 4
        assert tapped[offset:offset + nbytes] == mono[begin * 4:end * 4]
        assert tapped[offset + nbytes:offset + 2 * nbytes] == mono[begin * 4:end * 4]
    return {
        "result": "PASS_LIMITED",
        "device_runs": 0,
        "room_connections": 0,
        "output_samples_identical": FIXTURE_FRAMES,
        "capture_post_samples_identical": FIXTURE_FRAMES,
        "output_sha256": sha256(mixed).hexdigest(),
        "capture_post_sha256": sha256(capture).hexdigest(),
        "aec_pcm_and_state_equal_excluding_host_ns": True,
        "aec_epoch_counts": dict(Counter(record[7] for record in transport)),
        "linked_transport_requests": len(transport),
        "records": {point: len(rows) for point, (rows, _) in lanes.items()},
        "missing_payload_and_duplicate_rejected": True,
    }


if __name__ == "__main__":
    print(json.dumps(verify(*sys.argv[1:]), indent=2))
