#!/usr/bin/env bash
set -euo pipefail
umask 077

# The release's Apple target, without the CI's unrelated iOS and x86_64 slices.
release=150.7871.08
revision=7c1a802ab4e0d74f28ee997678346b3e753ef42a
builder_revision=0d1a5f8344c05bf0cf92efd313edcf3f4caf398c
depot_revision=2e69d2953ddf4a4c671c701773991ff68475db00
builder_sha=df5c0cd04db19f4a5f7ae3e31bf98ef0121b07e2bd9da0f7984beaf7f8a9327f
prefix_sha=649ca0ac6de2386261f978ddd03840855e851a14545840f975edce703e9b48ad

die() { printf '%s\n' "$*" >&2; exit 1; }
digest() { shasum -a 256 < "$1" | awk '{print $1}'; }

[[ $# == 2 && $2 == /* && -d $2 && $(uname -m) == arm64 && $(uname -s) == Darwin ]] ||
    die 'Usage: build_fixed_sdk.sh sync|baseline|observed ABSOLUTE_PRIVATE_BUILD_DIR (arm64 macOS)'
mode=$1
root=$(cd "$2" && pwd -P)
here=$(cd "$(dirname "$0")" && pwd -P)
stamp="$root/.aftelle-fixed-sdk"
if [[ ! -f $stamp ]]; then
    [[ $mode == sync && -z $(find "$root" -mindepth 1 -maxdepth 1 -print -quit) ]] ||
        die 'Use a new empty directory for sync, or a directory already owned by this build script.'
    printf '%s\n' "$revision" > "$stamp"
fi
[[ $(cat "$stamp") == "$revision" ]] || die 'Build directory is for another source pin.'

builder="$root/build-source"
work="$root/webrtc-work"
src="$work/_source/webrtc/src"
depot="$work/_source/depot_tools"
mkdir -p "$work" "$root/tmp"
export TMPDIR="$root/tmp"
export DEPOT_TOOLS_UPDATE=0
export GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=http.version GIT_CONFIG_VALUE_0=HTTP/1.1

bootstrap_depot_python() {
    if [[ ! -s $depot/python3_bin_reldir.txt ]]; then
        # The pinned gclient uses vpython. The GN wrapper also needs this separate Python bootstrap.
        bash -c 'source "$1/bootstrap_python3"; bootstrap_python3' _ "$depot"
    fi
    [[ -s $depot/python3_bin_reldir.txt ]] || die 'The pinned depot_tools Python bootstrap did not finish.'
}

if [[ $mode == sync && ! -d $builder ]]; then
    gh api "repos/webrtc-sdk/webrtc-build/tarball/$builder_revision" > "$root/build.tar.gz"
    mkdir "$builder"
    tar -xzf "$root/build.tar.gz" --strip-components 1 -C "$builder"
fi
[[ $(digest "$builder/scripts/build.py") == "$builder_sha" &&
   $(digest "$builder/scripts/patches/apple_prefix.patch") == "$prefix_sha" ]] ||
    die 'Official build script or Apple prefix patch does not match the release pin.'
grep -Fxq "WEBRTC_BUILD_VERSION=$release" "$builder/VERSION"
grep -Fxq "WEBRTC_COMMIT=$revision" "$builder/VERSION"

if [[ $mode == sync ]]; then
    if [[ ! -d $depot/.git ]]; then
        git init "$depot"
        git -C "$depot" remote add origin https://chromium.googlesource.com/chromium/tools/depot_tools.git
        git -C "$depot" fetch --depth 1 origin "$depot_revision"
        git -C "$depot" checkout --detach FETCH_HEAD
    fi
    [[ $(git -C "$depot" rev-parse HEAD) == "$depot_revision" ]] || die 'depot_tools revision changed.'
    bootstrap_depot_python
    python3 "$builder/scripts/build.py" sync apple --no-history --work-dir "$work" --commit "$revision" \
        2>&1 | tee "$root/source-sync.log"
    [[ $(git -C "$src" rev-parse HEAD) == "$revision" ]] || die 'Resolved WebRTC revision is wrong.'
    exit
fi

[[ $mode == baseline || $mode == observed ]] || die 'Choose sync, baseline, or observed.'
[[ $(git -C "$src" rev-parse HEAD) == "$revision" &&
   $(git -C "$depot" rev-parse HEAD) == "$depot_revision" ]] || die 'Run sync before building.'
[[ -f $work/_source/webrtc/.sync_stamp.json ]] || die 'Dependency sync did not finish.'
bootstrap_depot_python
python3 - "$work/_source/webrtc/.sync_stamp.json" "$revision" <<'PY'
import json, sys
with open(sys.argv[1], encoding='utf-8') as file:
    stamp = json.load(file)
if stamp.get('commit') != sys.argv[2] or stamp.get('target_os') != ['mac']:
    raise SystemExit('Dependency sync stamp does not match this Mac build.')
PY

output="$root/$mode"
[[ ! -e $output/LiveKitWebRTC.framework ]] || die 'This variant is already built. Preserve the artifact before rebuilding.'
mkdir -p "$output"

observation_patch=''
if [[ $mode == observed ]]; then
    # The official builder resets tracked files, but a failed build can leave these generated headers.
    for mapping in Trace.h:aftelle_trace.h TraceInternal.h:aftelle_trace_internal.h \
        PlayoutTrace.h:aftelle_playout_trace.h PlayoutTraceInternal.h:aftelle_playout_trace_internal.h; do
        header="$src/modules/audio_processing/aec3/${mapping#*:}"
        if [[ -e $header || -L $header ]]; then
            [[ ! -L $header ]] && cmp -s "$here/${mapping%%:*}" "$header" ||
                die 'An existing observation header differs from this source. Preserve it and use a fresh work directory.'
            rm -- "$header"
        fi
    done
    observation_patch="$output/aftelle-observation.patch"
    python3 - "$here" "$observation_patch" <<'PY'
from pathlib import Path
import sys

here, output = map(Path, sys.argv[1:])
patch = ''.join(
    (here / name).read_text(encoding='utf-8').rstrip('\n') + '\n'
    for name in ('webrtc-7c1a802.patch', 'webrtc-7c1a802-playout.patch')
)
for name, sdk_file in (
    ('Trace.h', 'aftelle_trace.h'), ('TraceInternal.h', 'aftelle_trace_internal.h'),
    ('PlayoutTrace.h', 'aftelle_playout_trace.h'),
    ('PlayoutTraceInternal.h', 'aftelle_playout_trace_internal.h'),
):
    path = f'modules/audio_processing/aec3/{sdk_file}'
    lines = (here / name).read_text(encoding='utf-8').splitlines()
    patch += f'diff --git a/{path} b/{path}\nnew file mode 100644\n--- /dev/null\n+++ b/{path}\n'
    patch += f'@@ -0,0 +1,{len(lines)} @@\n' + ''.join(f'+{line}\n' for line in lines)
output.write_text(patch, encoding='utf-8')
PY
fi

# Keep the official argument generation and framework target for both variants.
# The observed build adds one source patch after the official prefix patch.
python3 - "$builder/scripts/build.py" "$observation_patch" build apple_prefixed \
    --apple-slices macOS-arm64 --no-sync --keep-out --work-dir "$work" \
    --package-dir "$output/package" --commit "$revision" --jobs "${AFTELLE_WEBRTC_JOBS:-6}" \
    <<'PY' 2>&1 | tee "$output/build.log"
import runpy
import sys

script, patch, *args = sys.argv[1:]
namespace = runpy.run_path(script)
if patch:
    targets = namespace['TARGETS']
    original = targets['apple_prefixed']
    targets['apple_prefixed'] = original._replace(patches=[*original.patches, patch])
sys.argv = [script, *args]
namespace['main']()
PY

slice="$work/_out/build/apple_prefixed-release/macOS-arm64"
ditto "$slice/LiveKitWebRTC.framework" "$output/LiveKitWebRTC.framework"
cp "$slice/args.gn" "$output/args.gn"
{
    printf 'release=%s\nwebrtc_revision=%s\nbuilder_revision=%s\ndepot_tools_revision=%s\nvariant=%s\n' \
        "$release" "$revision" "$builder_revision" "$depot_revision" "$mode"
    printf 'framework_sha256=%s\ngn_args_sha256=%s\ndeps_sha256=%s\n' \
        "$(digest "$output/LiveKitWebRTC.framework/LiveKitWebRTC")" \
        "$(digest "$output/args.gn")" "$(digest "$src/DEPS")"
    if [[ -n $observation_patch ]]; then
        printf 'playout_observation_abi=1\n'
        printf 'observation_patch_sha256=%s\n' "$(digest "$observation_patch")"
    fi
    xcodebuild -version
} | tee "$output/build-manifest.txt"
