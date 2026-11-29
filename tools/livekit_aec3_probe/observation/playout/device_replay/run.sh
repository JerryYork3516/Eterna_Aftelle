#!/usr/bin/env bash
set -euo pipefail
umask 077

[[ $# == 4 && $1 == /* && $2 == /* && -d $2 && $3 == /* && $4 == /* ]] || {
  printf '%s\n' 'Usage: bash run.sh ABS_OBSERVED_SDK_CACHE ABS_EMPTY_RESULTS ABS_RUN_FOLDER ABS_RESIDENT_WAV' >&2
  exit 64
}
cache=$1
results=$(cd "$2" && pwd -P)
[[ -z $(find "$results" -mindepth 1 -maxdepth 1 -print -quit) ]] || exit 64
here=$(cd "$(dirname "$0")" && pwd -P)
probe=$(cd "$here/../../.." && pwd -P)
python3 -E "$here/../prepare.py" "$cache" "$results" test > "$results/link.log" 2>&1

xcrun --sdk macosx clang++ -std=c++17 -mmacosx-version-min=13.0 -O2 -fobjc-arc \
  -I "$probe" -F "$results/test" -Wl,-rpath,"$results/test" \
  -framework LiveKitWebRTC -framework AVFoundation -framework Foundation \
  "$here/ReplayResident.mm" "$probe/ProbeSupport.mm" "$probe/WaveFile.cpp" -o "$results/replay"
image="$results/test/LiveKitWebRTC.framework/LiveKitWebRTC"
python3 -E "$here/verify_run.py" "$results" "$3" "$4" "$image" | tee "$results/summary.json"
