#!/usr/bin/env python3
"""Render the NativeVoice-Test3-v3 acceptance table from one sealed export and operator notes."""
import argparse
from collections import Counter
import hashlib
import json
from pathlib import Path
import re
import sys


PASS = "PASS"
FAIL = "FAIL"
UNKNOWN = "INCONCLUSIVE"
MAX_NS = 50_000_000


def number(value):
    return value if type(value) is int and value >= 0 else None


def timestamp(row):
    return number(row.get("atNanoseconds")) or 0


def matched(rows, **fields):
    return [row for row in rows if all(row.get(key) == value for key, value in fields.items())]


def timed_clear(record, decision, source):
    r, c, h = (number(record.get(key)) for key in (
        "confirmedAtNanoseconds", "controllerReceivedAtNanoseconds", "hostCompletedAtNanoseconds",
    ))
    playback = record.get("playback") or {}
    authority = playback.get("authority") or {}
    token = number(source.get("token"))
    generation = number(source.get("generation"))
    if record.get("outcome") == "timedOut" and not h:
        return FAIL, "清理超时，缺匹配回调时标"
    if not (token and generation and r and c and h):
        return UNKNOWN, "缺清理令牌或时标"
    if not (
        record.get("decisionID") == decision.get("decision")
        and record.get("responseID") == source.get("response")
        and record.get("turnID") == source.get("turn")
        and record.get("generation") == generation
        and record.get("nextGeneration") == generation + 1
        and authority.get("runtimeGeneration") == generation
        and authority.get("routeEpoch") == source.get("routeEpoch")
        and record.get("requestedPlaybackToken") == playback.get("token") == token
        and record.get("clearToken") == token + 1
        and r == timestamp(decision)
        and 0 < r <= c <= h
    ):
        return FAIL, "决定、目标、代际、令牌或时标错配"
    detail = f"R→C {(c-r)/1e6:.3f} ms，C→H {(h-c)/1e6:.3f} ms，R→H {(h-r)/1e6:.3f} ms"
    return (PASS if record.get("outcome") == "completed" and h-r <= MAX_NS else FAIL), detail


def analyze(document, sha, notes, export_hash):
    if document.get("schemaVersion") != 1 or document.get("backend") != "apple_native_voice_transport":
        raise ValueError("需要联合窗口的独立技术诊断导出")
    if not re.fullmatch(r"[0-9a-f]{64}", sha) or document.get("buildBinarySHA256") != sha:
        raise ValueError("构建摘要不匹配")
    facts = document["facts"]
    acceptance = document["acceptance"]
    if acceptance.get("schemaVersion") != 1 or not acceptance.get("attempt"):
        raise ValueError("取证版本或运行身份缺失")
    events = acceptance["events"]
    sources = sorted(matched(events, kind="source_started"), key=timestamp)
    clears = facts["interruptionClears"]
    if notes.get("exportSHA256") != export_hash:
        raise ValueError("人工见证与本次导出不匹配")
    witness = notes.get("samples", [])
    ids = [row.get("playback") for row in witness]
    if len(set(ids)) != len(ids) or any(not number(i) or i > len(sources) for i in ids):
        raise ValueError("人工见证的播放序号重复或越界")
    if any(row.get("group") not in {"A", "B"} for row in witness):
        raise ValueError("存在未分类的试次")

    opening = matched(events, kind="provider_open")
    end = matched(events, kind="route_end", outcome="closed")
    providers = matched(events, kind="provider_generation")
    transport = facts.get("transport") or {}
    capture = transport.get("captureCounters") or {}
    source_counts = transport.get("sourceCounters") or {}
    capture_queue = facts.get("captureQueue") or {}
    counters = [capture.get("ringOverflowEvents"), capture.get("ringDroppedNativeFrames"),
                source_counts.get("underrunFrames"), source_counts.get("droppedRenderFacts"),
                capture_queue.get("overflowPackets")]
    coverage = (
        facts.get("sealed") is True and number(acceptance.get("dropped")) == 0
        and number(facts.get("droppedInterruptionClears")) == 0
        and number(acceptance.get("capacity")) == 2048 and 0 < len(events) <= 2048
        and len(clears) <= 16 and len(opening) == len(end) == 1 and bool(opening[0].get("wire"))
        and all(timestamp(row) for row in events)
        and all(row.get("lease") and number(row.get("routeEpoch")) is not None
                and number(row.get("generation")) is not None for row in events)
        and len({(row.get("lease"), row.get("routeEpoch")) for row in events}) == 1
        and all(p.get("wire") == opening[0].get("wire") for p in providers)
        and all(number(value) == 0 for value in counters)
    )
    policy_ok = len(opening) == 1 and opening[0].get("outcome") == (
        "type=semantic_vad_ec;threshold=0.2;silence_ms=800;create_response=false;interrupt_response=false"
    )
    vp = transport.get("voiceProcessing") or {}
    # The independent operation log establishes actual room conditions.
    preflight = notes.get("preflight", {})
    preflight_ok = all(preflight.get(flag) is True for flag in (
        "fixed_route", "standard_mic_mode", "approved_volume_groups", "recording_consent", "test_voice_consent",
    )) and all(vp.get(name) is expected for name, expected in (
        ("inputEnabled", True), ("outputEnabled", True), ("agcEnabled", True), ("bypassed", False), ("inputMuted", False),
    ))
    results = {"53-A": [], "53-B": [], "53-C": [], "53-D": [], "53-E": []}

    def add(gate, ordinal, status, message):
        results[gate].append((ordinal, status, message))

    used = set()
    for note in sorted(witness, key=lambda row: row["playback"]):
        i = note["playback"]
        source = sources[i-1]
        g = source.get("generation")
        token = source.get("token")
        response = source.get("response")
        turn = source.get("turn")
        events_g = matched(events, generation=g)
        handoffs = matched(events_g, kind="source_handoff", token=token, response=response)
        conf = matched(events_g, kind="confirmed", response=response, turn=turn)
        if note["group"] == "A":
            if conf or matched(clears, generation=g, responseID=response):
                add("53-A", i, FAIL, "独讲出现中断或清理")
                continue
            if len(handoffs) != 1 or note.get("quiet") is not True or note.get("audible") is not True:
                add("53-A", i, UNKNOWN, "缺完整交付或人工安静见证")
                continue
            tail = 1_000_000_000 if note.get("volume") == "tail" else 0
            if tail and note.get("tail_observed") is not True:
                add("53-A", i, UNKNOWN, "缺至少一秒尾声见证")
                continue
            if note.get("volume") == "high" and note.get("no_clipping") is not True:
                add("53-A", i, UNKNOWN, "缺预先批准的无削波较高档位见证")
                continue
            until = timestamp(handoffs[0]) + tail
            if not end or timestamp(end[0]) < until:
                add("53-A", i, UNKNOWN, "导出未覆盖尾声窗口")
                continue
            window = [row for row in events if timestamp(source) <= timestamp(row) <= until]
            harmful = {"user_turn", "response_authorized", "confirmed", "cancel_requested", "rebound",
                       "provider_generation", "tool_audit"}
            bad = [row for row in window if row["kind"] in harmful
                   or row["kind"] == "history_committed" and row.get("response") != response
                   or row["kind"] in {"relationship_result", "memory_result"} and row.get("value")]
            known_commits = matched(events_g, kind="history_committed", response=response)
            add("53-A", i, FAIL if bad or len(known_commits) > 1 else PASS,
                f"相关语音活动 {len(matched(window, kind='provider_vad'))} 次，违规事实 {len(bad)} 条")
            continue

        if len(conf) != 1:
            verdict = FAIL if len(conf) > 1 or (coverage and note.get("attempted") is True) else UNKNOWN
            for gate in ("53-B", "53-C", "53-D", "53-E"):
                add(gate, i, verdict if gate == "53-B" else UNKNOWN, "缺唯一在播目标决定")
            continue
        decision = conf[0]
        d = decision.get("decision")
        used.add(d)
        if type(g) is not int or not d or not response:
            raise ValueError("无效中断身份")
        requests = matched(events_g, kind="cancel_requested", response=response)
        bindings = matched(events_g, kind="provider_response", response=response)
        wire = bindings[0].get("wire") if len(bindings) == 1 else None
        sends = matched(events_g, kind="cancel_enqueued", wire=wire) if wire else []
        terminals = matched(events, kind="provider_terminal", wire=wire) if wire else []
        prior_terminal = any(timestamp(row) <= timestamp(decision) and row.get("outcome") in {
            "completed", "cancelled", "failed", "incomplete",
        } for row in terminals)
        next_provider = matched(providers, generation=g+1, value=g, outcome="old_generation_retired")
        triggers = matched(events_g, kind="adopted_trigger", decision=d)
        rebound = matched(events, kind="rebound", generation=g+1, decision=d)
        fence = matched(events, kind="capture_fenced", generation=g+1)
        receipts = matched(clears, decisionID=d)
        e_verdict, e_note = (timed_clear(receipts[0], decision, source) if len(receipts) == 1
                             else (FAIL if receipts else UNKNOWN, "清理记录重复或缺失"))
        add("53-E", i, e_verdict, e_note)

        cancel_ok = (len(requests) == len(sends) == len(next_provider) == 1 and requests[0].get("wire") == wire
                     and timestamp(decision) <= timestamp(requests[0]) <= timestamp(sends[0]) <= timestamp(next_provider[0])
                     ) or (prior_terminal and not requests and not sends)
        if not cancel_ok or len(triggers) != 1 or len(rebound) != 1 or e_verdict != PASS:
            b = FAIL if coverage or e_verdict == FAIL else UNKNOWN
        else:
            b = PASS if note.get("clean_interruption") is True else (
                FAIL if note.get("clean_interruption") is False else UNKNOWN)
        add("53-B", i, b, f"触发 {len(triggers)}，取消入队 {len(sends)}，服务端终态 {len(terminals)}，恢复 {len(rebound)}")
        vad = [row for row in matched(events_g, kind="provider_vad")
               if timestamp(source) <= timestamp(row) <= timestamp(decision)
               and row.get("response") in (None, response)]
        overlap = note.get("overlap") is True and note.get("audible") is True
        add("53-C", i, PASS if overlap and vad and b == PASS else UNKNOWN,
            "人工重叠与同次 Source、VAD 匹配" if overlap and vad else "未建立真实重叠见证")

        next_gen = matched(events, generation=g+1)
        uplink = matched(next_gen, kind="uplink_enqueued")
        renewed = [row for row in matched(next_gen, kind="source_handoff")
                   if row.get("response") != response and row.get("token") != token
                   and len(matched(next_gen, kind="source_started", token=row.get("token"),
                                   response=row.get("response"), turn=row.get("turn"))) == 1
                   and len(matched(next_gen, kind="response_authorized", turn=row.get("turn"))) == 1
                   and len(matched(next_gen, kind="response_submission", turn=row.get("turn"), outcome="accepted")) == 1]
        if len(fence) == 1:
            renewed = [row for row in renewed if any(timestamp(fence[0]) <= timestamp(a) < timestamp(row) for a in uplink)]
        else:
            renewed = []
        old_effects = [row for row in events_g if timestamp(row) >= timestamp(decision)
                       and row["kind"] in {"history_committed", "source_started", "source_handoff", "response_authorized",
                                           "memory_result", "relationship_result", "tool_audit"}
                       and not (row["kind"] in {"memory_result", "relationship_result"} and row.get("value") == 0)
                       and not (row["kind"] == "tool_audit" and "stale/rejected" in (row.get("outcome") or ""))]
        rejected = sum(row.get("occurrences", 1) for row in matched(events, kind="old_rejected")
                       if timestamp(row) >= timestamp(decision) and (
                           row.get("response") == response or wire and row.get("wire") == wire))
        d_verdict = FAIL if old_effects else (
            PASS if (len(rebound) == len(fence) == len(next_provider) == 1 and renewed and e_verdict == PASS
                     and receipts[0]["hostCompletedAtNanoseconds"] <= timestamp(fence[0]) <= timestamp(rebound[0]))
            else UNKNOWN)
        add("53-D", i, d_verdict, f"旧代拒绝见证 {rejected}，违规副作用 {len(old_effects)}，N+1 完整轮次 {len(renewed)}")

    counts = Counter(row["group"] for row in witness)
    volume = Counter(row.get("volume") for row in witness if row["group"] == "A")
    positions = {row.get("position") for row in witness if row["group"] == "B"}
    efforts = {row.get("effort") for row in witness if row["group"] == "B"}
    required = {
        "53-A": counts["A"] == 5 and volume == {"normal": 2, "high": 2, "tail": 1},
        "53-B": counts["B"] == 10 and positions >= {"early", "middle", "late"}
                and efforts >= {"soft", "normal", "strong"}
                and any(row["group"] == "B" and row.get("short") is True for row in witness),
        "53-C": counts["B"] == 10,
        "53-D": counts["B"] == 10,
        "53-E": counts["B"] == 10 and len(clears) == len(used) == 10,
    }
    summaries = {}
    for gate, rows in results.items():
        passed = sum(status == PASS for _, status, _ in rows)
        if any(status == FAIL for _, status, _ in rows):
            summaries[gate] = FAIL
        elif gate == "53-C":
            summaries[gate] = PASS if coverage and preflight_ok and policy_ok and required[gate] and passed >= 3 else UNKNOWN
        else:
            summaries[gate] = PASS if coverage and preflight_ok and policy_ok and required[gate] and passed == len(rows) else UNKNOWN
    return results, summaries, coverage, policy_ok, preflight_ok


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("export", type=Path)
    parser.add_argument("--build-sha256", required=True)
    parser.add_argument("--notes", type=Path)
    args = parser.parse_args()
    try:
        data = args.export.read_bytes()
        document = json.loads(data)
        digest = hashlib.sha256(data).hexdigest()
        if args.notes is None:
            starts = matched(document["acceptance"]["events"], kind="source_started")
            print(json.dumps({"exportSHA256": digest, "preflight": {}, "samples": [
                {"playback": index, "group": ""} for index in range(1, len(starts)+1)
            ]}, indent=2))
            return 0
        notes = json.loads(args.notes.read_bytes())
        results, summaries, coverage, policy, preflight = analyze(document, args.build_sha256, notes, digest)
    except (OSError, ValueError, TypeError, KeyError, AttributeError):
        print("输入不完整或无法与指定构建、诊断和人工见证配对", file=sys.stderr)
        return 2
    print("# NativeVoice-Test3-v3")
    print(f"\n取证覆盖 {'齐全' if coverage else '不足'}，模型配置 {'符合' if policy else '待核验'}，现场条件 {'符合' if preflight else '待核验'}\n")
    print("| 项目 | 结果 | 逐次记录 |\n| --- | --- | --- |")
    for gate, rows in results.items():
        detail = "<br>".join(f"播放 {i} {status} · {note}" for i, status, note in rows)
        print(f"| {gate} | {summaries[gate]} | {detail or '无样本'} |")
    return int(not all(value == PASS for value in summaries.values()))


if __name__ == "__main__":
    sys.exit(main())
