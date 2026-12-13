import copy
import unittest
from check import analyze, PASS, FAIL, UNKNOWN


BUILD = "a" * 64
EXPORT = "b" * 64
POLICY = "type=semantic_vad_ec;threshold=0.2;silence_ms=800;create_response=false;interrupt_response=false"


def fixture():
    events = []
    clears = []
    notes = {
        "exportSHA256": EXPORT,
        "preflight": dict.fromkeys(
            ("fixed_route", "standard_mic_mode", "approved_volume_groups", "recording_consent", "test_voice_consent"), True
        ),
        "samples": [],
    }

    def event(kind, ns, generation, **extra):
        events.append(dict(kind=kind, atNanoseconds=ns, generation=generation, lease="lab", routeEpoch=1, **extra))

    event("provider_open", 1, 1, wire="connection", outcome=POLICY)
    event("listening", 2, 1)
    for n, volume in enumerate(("normal", "normal", "high", "high", "tail"), 1):
        at = n * 3_000_000_000
        event("source_started", at, 1, turn=f"a{n}", response=f"a{n}", token=n)
        event("source_handoff", at+1, 1, turn=f"a{n}", response=f"a{n}", token=n)
        notes["samples"].append(dict(playback=n, group="A", quiet=True, audible=True, tail_observed=True,
                                     no_clipping=True, volume=volume))
    for n in range(10):
        g = n+1
        at = (n+10) * 3_000_000_000
        token, turn, response, decision, wire = 10+n*4, f"t{n}", f"r{n}", f"d{n}", f"w{n}"
        binding = dict(turn=turn, response=response)
        event("provider_response", at-1, g, wire=wire, **binding)
        event("source_started", at, g, token=token, **binding)
        event("provider_vad", at+1, g, **binding)
        r = at+3
        event("confirmed", r, g, decision=decision, **binding)
        event("adopted_trigger", at+2, g, decision=decision, **binding)
        event("cancel_requested", at+4, g, wire=wire, **binding)
        event("cancel_enqueued", at+5, g, wire=wire)
        # The first case has a remote terminal. The others have verified same-connection isolation.
        if n == 0:
            event("provider_terminal", at+6, g+1, wire=wire, outcome="cancelled")
        event("provider_generation", at+7, g+1, wire="connection", outcome="old_generation_retired", value=g)
        event("capture_fenced", at+50_000_010, g+1, token=token+2, value=1)
        event("rebound", at+50_000_011, g+1, decision=decision)
        event("uplink_enqueued", at+50_000_012, g+1, value=1)
        after = dict(turn=f"after{n}", response=f"after{n}")
        event("response_authorized", at+100_000_000, g+1, turn=after["turn"])
        event("response_submission", at+110_000_000, g+1, turn=after["turn"], outcome="accepted")
        event("source_started", at+120_000_000, g+1, token=token+3, **after)
        event("source_handoff", at+130_000_000, g+1, token=token+3, **after)
        clears.append({
            "decisionID": decision, "turnID": turn, "responseID": response, "generation": g,
            "nextGeneration": g+1, "requestedPlaybackToken": token, "clearToken": token+1,
            "playback": {"token": token, "authority": {"runtimeGeneration": g, "routeEpoch": 1}},
            "confirmedAtNanoseconds": r, "controllerReceivedAtNanoseconds": r+1_000_000,
            "hostCompletedAtNanoseconds": r+50_000_000, "outcome": "completed",
        })
        notes["samples"].append(dict(playback=6+n*2, group="B", attempted=True,
                                     clean_interruption=True, audible=True, overlap=n < 3, short=n == 0,
                                     position=("early", "middle", "late")[n % 3],
                                     effort=("soft", "normal", "strong")[n % 3]))
    event("route_end", 90_000_000_000, 11, outcome="closed")
    return {
        "schemaVersion": 1, "backend": "apple_native_voice_transport", "buildBinarySHA256": BUILD,
        "acceptance": {"schemaVersion": 1, "attempt": "synthetic", "capacity": 2048, "dropped": 0, "events": events},
        "facts": {
            "sealed": True, "droppedInterruptionClears": 0, "interruptionClears": clears,
            "transport": {
                "captureCounters": dict(ringOverflowEvents=0, ringDroppedNativeFrames=0),
                "sourceCounters": dict(underrunFrames=0, droppedRenderFacts=0),
                "voiceProcessing": dict(inputEnabled=True, outputEnabled=True, agcEnabled=True, bypassed=False, inputMuted=False),
            },
            "captureQueue": dict(overflowPackets=0),
        },
    }, notes


class AcceptanceTableTest(unittest.TestCase):
    def setUp(self):
        self.data, self.notes = fixture()

    def status(self, gate):
        return analyze(self.data, BUILD, self.notes, EXPORT)[1][gate]

    def test_all_rows(self):
        results, summaries, coverage, policy, preflight = analyze(self.data, BUILD, self.notes, EXPORT)
        self.assertTrue(coverage and policy and preflight)
        self.assertEqual(set(summaries.values()), {PASS})
        self.assertEqual(len(results["53-E"]), 10)

    def test_history_effect_of_old_generation_fails(self):
        event = self.data["acceptance"]["events"]
        retired = next(row for row in event if row["kind"] == "confirmed")
        event.append(dict(retired, kind="history_committed", atNanoseconds=retired["atNanoseconds"] + 50))
        self.assertEqual(self.status("53-D"), FAIL)

    def test_mismatched_token_then_timeout(self):
        original = copy.deepcopy(self.data["facts"]["interruptionClears"][0])
        self.data["facts"]["interruptionClears"][0]["clearToken"] += 5
        self.assertEqual(self.status("53-E"), FAIL)
        self.data["facts"]["interruptionClears"][0] = original
        original["hostCompletedAtNanoseconds"] += 1
        self.assertEqual(self.status("53-E"), FAIL)

    def test_no_audio_witness_cannot_pass(self):
        self.notes["samples"][5]["overlap"] = False
        self.assertEqual(self.status("53-C"), UNKNOWN)

    def test_dropped_or_lost_fact_blocks(self):
        self.data["acceptance"]["dropped"] = 1
        self.assertEqual(self.status("53-A"), UNKNOWN)
        self.data["acceptance"]["dropped"] = 0
        del self.data["facts"]["interruptionClears"][0]["confirmedAtNanoseconds"]
        self.assertEqual(self.status("53-E"), UNKNOWN)

    def test_wrong_attempt_artifact_rejected(self):
        with self.assertRaises(ValueError):
            analyze(self.data, BUILD, self.notes, "wrong")
        with self.assertRaises(ValueError):
            analyze(self.data, "c" * 64, self.notes, EXPORT)

    def test_false_action_during_negative_control(self):
        at = 3_000_000_000
        self.data["acceptance"]["events"].append(dict(
            kind="response_authorized", atNanoseconds=at, generation=1, lease="lab", routeEpoch=1
        ))
        self.assertEqual(self.status("53-A"), FAIL)


if __name__ == "__main__":
    unittest.main()
