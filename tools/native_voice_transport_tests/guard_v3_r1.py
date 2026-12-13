#!/usr/bin/env python3
"""Check the reviewed T3.4-R1 source and offline build pair, preserving the legacy verdict."""
import argparse
from contextlib import redirect_stdout
import hashlib
import io
from pathlib import Path
import plistlib
import re
import subprocess
import sys

sys.dont_write_bytecode = True
from guard_v3 import LEGACY, ROOT, SCOPE, audit, callback_calls, external_calls, git, require

SOURCE = "484470d2636d9860c7ac3da42e6abc485ccc01c4"
APP = "apps/macos/Aftelle/"
PROJECT = APP + "Aftelle.xcodeproj/project.pbxproj"
P4_SOURCE = "c9838c99a5fd2d965587f5601a5c0377e1f58026"
APPROVED = "2d69514ce46dec6f56c8aaa93d4fb693eaf546e6"
RELEASE_GUARD = "tools/realtime_release_route_guard/check.sh"
LEGACY_FAILURES = {
    48: (1, 1), 53: (2, 2), 82: (5, 58), 100: (1, 1), 105: (1, 1),
    106: (1, 1), 113: (1, 1), 114: (1, 1), 181: (1, 1), 183: (1, 1),
    206: (1, 56), 235: (2, 10),
}
LAB_FLAGS = {
    "APPLE_VP_QWEN38_LAB", "APPLE_NATIVE_VOICE_P4_DEVICE_AUTHORIZED",
    "APPLE_NATIVE_VOICE_ACOUSTIC_EVIDENCE_AUTHORIZED", "NATIVE_VOICE_P3_OFFLINE_TEST",
    "NATIVE_VOICE_ACOUSTIC_EVIDENCE_OFFLINE_TEST", "NATIVE_VOICE_V3_AUDIT", "NATIVE_VOICE_LIVEKIT_AEC3",
}


def read_plist(data):
    return plistlib.loads(subprocess.check_output(["plutil", "-convert", "xml1", "-o", "-", "-"], input=data))


def check_localizations():
    additions = []
    for locale in ("en", "zh-Hans"):
        path = f"{APP}{locale}.lproj/Localizable.strings"
        old = read_plist(git("show", P4_SOURCE + ":" + path))
        data = (ROOT / path).read_bytes()
        new = read_plist(data)
        keys = new.keys() - old.keys()
        require(all(new.get(key) == value for key, value in old.items()), "localization override " + locale)
        require(len(re.findall(rb'^\s*"[^"]+"\s*=', data, re.M)) == len(new), "duplicate strings " + locale)
        require(keys and all(key.startswith(("nativeVoiceAcousticEvidence.", "nativeVoiceAcousticLab.",
                                            "nativeVoiceSameFrame.")) for key in keys), "unknown lab strings")
        additions.append(keys)
    require(additions[0] == additions[1], "added localization keys disagree")
    print("localization_existing_values_preserved added_keys_per_locale", len(additions[0]))


def check_project():
    new = read_plist((ROOT / PROJECT).read_bytes())
    new_objects = new.pop("objects")
    require(not LAB_FLAGS.intersection(re.findall(r"\w+", (ROOT / PROJECT).read_text())),
            "authorization or audit condition enabled by default")
    for line, base, added_files in ((106, "b1dedd8b02680eb5bfa4c676421cd0da421e1afe", 9),
                                    (181, "8d4d2a6cbc1566dacba5229826bf98adac9b00c9", 11),
                                    (183, "5ef549f634a0cb75eaca6e49c0a903214261119a", 18)):
        old = read_plist(git("show", base + ":" + PROJECT))
        old_objects = old.pop("objects")
        require(new == old and old_objects.keys() <= new_objects.keys(), f"project root or removed object {line}")
        added = {k: new_objects[k] for k in new_objects.keys() - old_objects.keys()}
        refs = {k for k, value in added.items() if value["isa"] == "PBXFileReference"}
        builds = {k for k, value in added.items() if value["isa"] == "PBXBuildFile"}
        require(len(refs) == len(builds) == added_files and refs | builds == added.keys()
                and {added[k]["fileRef"] for k in builds} == refs, f"project source pairs {line}")
        seen_refs, seen_builds = [], []
        for key, prior in old_objects.items():
            actual = new_objects[key].copy()
            kind = actual["isa"]
            if kind == "PBXGroup" and actual.get("children"):
                seen_refs.extend(k for k in actual["children"] if k in refs)
                actual["children"] = [k for k in actual["children"] if k not in refs]
            if kind == "PBXSourcesBuildPhase":
                seen_builds.extend(k for k in actual["files"] if k in builds)
                actual["files"] = [k for k in actual["files"] if k not in builds]
            if kind == "XCBuildConfiguration" and actual["name"] == "Debug" and actual != prior:
                settings = actual["buildSettings"].copy()
                for field, flags in (
                    ("SWIFT_ACTIVE_COMPILATION_CONDITIONS", ["NATIVE_VOICE_SAME_FRAME_DIAGNOSTICS", "NATIVE_VOICE_DIRECT_VPIO"]),
                    ("GCC_PREPROCESSOR_DEFINITIONS", ["NATIVE_VOICE_SAME_FRAME_DIAGNOSTICS=1", "NATIVE_VOICE_DIRECT_VPIO=1"]),
                ):
                    words = settings[field] if isinstance(settings[field], list) else settings[field].split()
                    require(all(words.count(flag) == 1 for flag in flags), "wrong Debug flags")
                    kept = [word for word in words if word not in flags]
                    settings[field] = kept if isinstance(settings[field], list) else " ".join(kept)
                actual["buildSettings"] = settings
            require(actual == prior, f"unexpected project semantic delta {line} {key}")
        require(sorted(seen_refs) == sorted(refs) and sorted(seen_builds) == sorted(builds),
                "unbound or duplicated source member")
        print("project_equivalence", line, "added_source_pairs", added_files)


def check_artifacts(debug, release):
    strings = {"--apple-vp-qwen38-lab", "--authorize-qwen38-system-test-voice",
               "semantic_vad_ec", "qwen3.8-omni-flash-realtime"}
    symbols = ("enableAppleVPQwen38LabModelVAD", "MacSpeechNativeInterruptionClear",
               "AppleNativeVoiceAcousticLabLaunch")
    for expected, binary in ((True, debug), (False, release)):
        literals = set(subprocess.check_output(["strings", "-a", str(binary)], text=True, errors="replace").splitlines())
        symbols_raw = subprocess.check_output(["xcrun", "nm", str(binary)])
        names = subprocess.check_output(["xcrun", "swift-demangle"], input=symbols_raw).decode()
        require(all((value in literals) == expected for value in strings), "lab literal isolation")
        require(all((name in names) == expected for name in symbols), "lab symbol isolation")
        if not expected:
            require(all(name not in names for name in ("NativeVoiceSameFrameLabView", "NativeVoiceLiveKitLabView")),
                    "experimental window symbol in Release")
            require("startRealtimeResidentBrainRoute" in names, "Release route missing")
        print("debug_sha256" if expected else "release_sha256", hashlib.sha256(binary.read_bytes()).hexdigest())


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--debug", required=True, type=Path, help="fresh authorized-flag Debug build executable")
    parser.add_argument("--release", required=True, type=Path, help="fresh standard Release build executable")
    args = parser.parse_args()

    tests = "tools/native_voice_transport_p3_tests"
    require(not git("diff", SOURCE, "--name-only", "--", *SCOPE, tests)
            and not git("diff", "--cached", SOURCE, "--name-only", "--", tests)
            and not git("ls-files", "--others", "--exclude-standard", "--", tests),
            "source or regression differs from reviewed commit")
    for path in (RELEASE_GUARD, "tools/native_voice_transport_tests/guard_v3.py"):
        require((ROOT / path).read_bytes() == git("show", APPROVED + ":" + path), "Guard drift " + path)
    log = io.StringIO()
    with redirect_stdout(log):
        legacy_status = audit(LEGACY, SOURCE)
    print(log.getvalue(), end="")
    failures = {int(line): (int(count), int(total)) for line, count, total in
                re.findall(r"^failed_site (\d+) (\d+) / (\d+)", log.getvalue(), re.M)}
    require(legacy_status == 1 and failures == LEGACY_FAILURES, "unexpected legacy outcome")
    require("legacy_first_failure_line 48\n" in log.getvalue()
            and "assertion_sites 53 evaluations 225 failed 18\n" in log.getvalue(), "legacy census changed")
    print("reviewed_source", SOURCE)
    print("source_manifest_sha256", hashlib.sha256(git("ls-tree", "-r", SOURCE, "--", *SCOPE)).hexdigest())

    check_localizations()
    check_project()
    subprocess.run(["bash", str(ROOT / RELEASE_GUARD)], cwd=ROOT, check=True)
    check_artifacts(args.debug, args.release)
    graph = callback_calls()
    calls = external_calls(graph)
    expected_calls = {"AudioUnitRender", "llvm.memcpy.p0.p0.i64", "llvm.memset.p0.i64",
                      "llvm.fabs.f32", "llvm.fabs.f64"}
    require(calls == expected_calls, "C callback external calls changed")
    graph["offer_same_frame"].add("calloc")
    require(external_calls(graph) - expected_calls == {"calloc"}, "allocation negative control")
    print("callback_external_calls", *sorted(calls))
    print("legacy_guard=FAIL")
    print("v3_r1_equivalent_checks=PASS legacy_sites", *sorted(failures))


if __name__ == "__main__":
    main()
