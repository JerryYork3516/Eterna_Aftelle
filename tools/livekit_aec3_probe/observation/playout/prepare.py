from hashlib import sha256
from pathlib import Path
import json
import shutil
import subprocess
import sys


cache, output = map(Path, sys.argv[1:3])
here = Path(__file__).resolve().parent
observation = here.parent
source = cache / "webrtc-work/_source/webrtc/src"
base_manifest = (cache / "observed/build-manifest.txt").read_text()
is_playout_build = "playout_observation_abi=1" in base_manifest.splitlines()
units = [
    ("audio/audio_transport_impl.cc", "obj/audio/audio/audio_transport_impl.o", "obj/audio/libaudio.a"),
    ("modules/audio_device/audio_engine_device.mm",
     "obj/modules/audio_device/audio_device_impl/audio_engine_device.o",
     "obj/modules/audio_device/libaudio_device_impl.a"),
    ("modules/audio_processing/audio_processing_impl.cc",
     "obj/modules/audio_processing/audio_processing/audio_processing_impl.o",
     "obj/modules/audio_processing/libaudio_processing.a"),
]


def build(name, test):
    work = output / name
    overlay = work / "overlay"
    selects = list(units)
    if test:
        selects.append(("audio/audio_state.cc", "obj/audio/audio/audio_state.o", "obj/audio/libaudio.a"))
    for relative, _, _ in selects:
        target = overlay / relative
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(source / relative, target)
    for original, sdk_name in (("PlayoutTrace.h", "aftelle_playout_trace.h"),
                               ("PlayoutTraceInternal.h", "aftelle_playout_trace_internal.h")):
        header = overlay / "modules/audio_processing/aec3" / sdk_name
        header.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(observation / original, header)
    if not is_playout_build:
        subprocess.run(["git", "-C", str(overlay), "apply", "--whitespace=error",
                        str(observation / "webrtc-7c1a802-playout.patch")], check=True)
    if test:
        audio_state = overlay / "audio/audio_state.cc"
        state = audio_state.read_text().replace("#include <algorithm>", "#include <algorithm>\n#include <atomic>", 1)
        signature = "AudioTransport* AudioState::audio_transport() {"
        assert state.count(signature) == 1
        state = state.replace(signature, signature + """
  aftelle_playout_test::factory_transport.store(&audio_transport_, std::memory_order_release);""")
        state = state.replace("namespace webrtc {\n", """namespace webrtc {
namespace aftelle_playout_test {
std::atomic<AudioTransport*> factory_transport{nullptr};
}  // namespace aftelle_playout_test
""", 1)
        audio_state.write_text(state)
        with (overlay / "modules/audio_device/audio_engine_device.mm").open("a") as audio_engine:
            audio_engine.write("\n" + (here / "OfflineNative.inc").read_text())
    plan = work / "units.json"
    plan.write_text(json.dumps(selects))
    subprocess.run([sys.executable, str(observation / "playout_comparison/relink.py"),
                    str(work), str(cache), str(plan)], check=True)
    if not test:
        binary = work / "LiveKitWebRTC.framework/LiveKitWebRTC"
        lines = [line for line in base_manifest.splitlines()
                 if not line.startswith(("framework_sha256=", "playout_observation_abi=", "playout_patch_sha256="))]
        patch = observation / "webrtc-7c1a802-playout.patch"
        lines += ["playout_observation_abi=1", "playout_patch_sha256=" + sha256(patch.read_bytes()).hexdigest(),
                  "framework_sha256=" + sha256(binary.read_bytes()).hexdigest()]
        (work / "build-manifest.txt").write_text("\n".join(lines) + "\n")


for variant in sys.argv[3:]:
    if variant not in ("candidate", "test"):
        raise SystemExit("Choose candidate or test.")
    build(variant, variant == "test")
