#!/usr/bin/env bash
set -euo pipefail
umask 077
[[ $# -eq 2 && $1 == /* && $2 == /* ]] || { printf '%s\n' 'Usage: bash reproduce.sh ABS_REPO_ROOT ABS_FIXED_SDK_BUILD_ROOT' >&2; exit 64; }
repo=$1
sdk_cache=$2
sources=$(cd "$(dirname "$0")" && pwd -P)
work=$(mktemp -d "${TMPDIR:-/tmp}/aftelle-playout-reproduction.XXXXXX")
cd "$work"
cp "$sources"/{relink.py,PlayoutAudit.mm,fixture.py,compare.py} .
mkdir -p overlay/audio
native="$sdk_cache/webrtc-work/_source/webrtc/src"
cp "$native"/audio/{audio_state.cc,audio_transport_impl.cc} overlay/audio/
cp "$sources/aftelle_offline_playout_audit.h" overlay/audio/
git -C "$work/overlay" apply --whitespace=error "$sources/webrtc-7c1a802-playout.patch"
python3 relink.py "$work" "$sdk_cache" > relink.log 2>&1
probe="$repo/tools/livekit_aec3_probe"
xcrun --sdk macosx clang++ -std=c++17 -mmacosx-version-min=13.0 -O2 -Wall -Wextra -Werror -Wno-unused-parameter -fobjc-arc \
    -I "$probe" -F "$work" -Wl,-rpath,"$work" \
    -framework LiveKitWebRTC -framework AVFoundation -framework Foundation PlayoutAudit.mm \
    "$probe/ProbeSupport.mm" -o playout-audit
python3 fixture.py
framework="$work/LiveKitWebRTC.framework/LiveKitWebRTC"
run() {
    local arm=$1
    shift
    /usr/bin/sandbox-exec -p '(version 1)(allow default)(deny network*)' \
        ./playout-audit "$framework" "$arm" fixture "final-$arm" "$@" >"final-$arm.log" 2>&1
}
run receive
run inject final-receive.pre-out.bin
run shifted final-receive.pre-out.bin
python3 -E compare.py > comparison.log
printf '%s\n' "$work/evidence.json"
