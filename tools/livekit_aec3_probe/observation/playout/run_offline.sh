#!/usr/bin/env bash
set -euo pipefail
umask 077

[[ $# == 2 && $1 == /* && $2 == /* && -d $2 ]] || {
  printf '%s\n' 'Usage: bash run_offline.sh ABS_OBSERVED_SDK_CACHE ABS_EMPTY_RESULTS_DIRECTORY' >&2
  exit 64
}
cache=$1
results=$(cd "$2" && pwd -P)
[[ -z $(find "$results" -mindepth 1 -maxdepth 1 -print -quit) ]] || exit 64
here=$(cd "$(dirname "$0")" && pwd -P)
probe=$(cd "$here/../.." && pwd -P)

python3 -E "$here/prepare.py" "$cache" "$results" candidate test > "$results/link.log" 2>&1
xcrun --sdk macosx clang++ -std=c++17 -mmacosx-version-min=13.0 -O2 -Wall -Wextra -Werror -Wno-unused-parameter -fobjc-arc \
  -I "$probe" -F "$results/test" -Wl,-rpath,"$results/test" \
  -framework LiveKitWebRTC -framework Foundation -framework AVFoundation \
  "$here/OfflineProbe.mm" "$probe/ProbeSupport.mm" -o "$results/offline-probe"
image="$results/test/LiveKitWebRTC.framework/LiveKitWebRTC"
for arm in off on; do
  /usr/bin/sandbox-exec -p '(version 1)(allow default)(deny network*)' \
    "$results/offline-probe" "$image" "$arm" "$results/$arm" > "$results/$arm.log" 2>&1
done
python3 -E "$here/verify.py" "$results/off" "$results/on" | tee "$results/evidence.json"
