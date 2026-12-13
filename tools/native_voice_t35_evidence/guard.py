#!/usr/bin/env python3
"""Verify the T3.5 evidence candidate without changing the historical guards."""
import argparse
from contextlib import redirect_stdout
import hashlib
import io
from pathlib import Path
import re
import subprocess
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "native_voice_transport_tests"))
from guard_v3 import LEGACY, ROOT, SCOPE, audit, callback_calls, external_calls, git, require
from guard_v3_r1 import LEGACY_FAILURES, RELEASE_GUARD, check_artifacts, check_localizations, check_project


BASE = "84d49aad5101901e750d069ba961909384b26272"
SOURCE = "623fffc6835e0e06a7d280ada8a6a2220d8219f7"
SOURCE_MANIFEST_SHA256 = "18706f8aecf83892dc2fbc9627b619c7881808896583e0a40d16512b6bb9294a"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--debug", required=True, type=Path)
    parser.add_argument("--release", required=True, type=Path)
    args = parser.parse_args()

    for path in (RELEASE_GUARD, "tools/native_voice_transport_tests/guard_v3.py",
                 "tools/native_voice_transport_tests/guard_v3_r1.py"):
        require((ROOT / path).read_bytes() == git("show", BASE + ":" + path), "historical guard changed")
    require(hashlib.sha256(git("ls-tree", "-r", SOURCE, "--", *SCOPE)).hexdigest() == SOURCE_MANIFEST_SHA256,
            "source manifest differs")
    require(not git("diff", "--name-only", BASE, SOURCE, "--", "apps/macos/NativeVoiceTransport",
                    "apps/macos/RuntimeCore/QwenRealtimeRuntimeComposition.swift"),
            "protected transport, DSP, or Qwen composition changed")

    census = io.StringIO()
    with redirect_stdout(census):
        old = audit(LEGACY, SOURCE)
    report = census.getvalue()
    print(report, end="")
    failures = {int(line): (int(failed), int(total))
                for line, failed, total in re.findall(r"^failed_site (\d+) (\d+) / (\d+)", report, re.M)}
    require(old == 1 and failures == {**LEGACY_FAILURES, 82: (6, 58)}, "legacy assertion outcomes changed")
    require("legacy_first_failure_line 48\n" in report
            and "assertion_sites 53 evaluations 225 failed 19\n" in report, "legacy census changed")

    check_localizations()
    check_project()
    subprocess.run(["bash", str(ROOT / RELEASE_GUARD)], cwd=ROOT, check=True)
    check_artifacts(args.debug, args.release)
    for expected, binary in ((True, args.debug), (False, args.release)):
        raw = subprocess.check_output(["xcrun", "nm", str(binary)])
        symbols = subprocess.check_output(["xcrun", "swift-demangle"], input=raw)
        require(all((symbol in symbols) == expected for symbol in (
            b"NativeVoiceAcceptanceEvent", b"beginNativeVoiceAcceptance", b"recordNativeVoiceAcceptance",
        )), "T3.5 evidence leaked or Debug evidence missing")
    graph = callback_calls()
    expected = {"AudioUnitRender", "llvm.memcpy.p0.p0.i64",
                "llvm.memset.p0.i64", "llvm.fabs.f32", "llvm.fabs.f64"}
    require(external_calls(graph) == expected, "C callback external calls changed")
    graph["offer_same_frame"].add("calloc")
    require(external_calls(graph) - expected == {"calloc"}, "allocation control")
    print("legacy_guard=FAIL")
    print("t35_equivalent_guard=PASS")
    print("t35_source", SOURCE, SOURCE_MANIFEST_SHA256)


if __name__ == "__main__":
    main()
