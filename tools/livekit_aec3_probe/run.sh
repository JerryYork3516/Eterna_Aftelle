#!/usr/bin/env bash
set -euo pipefail
umask 077

if [[ "$(uname -s)" != Darwin ]]; then
  echo 'The audio probe requires macOS and Xcode command-line tools.' >&2
  exit 1
fi

usage() {
  echo 'Usage: run.sh [--offline | --device-self-test | --device --authorize-device --standard-mic-mode RESIDENT.wav RECORDING.wav]' >&2
  echo '       LIVEKIT_WEBRTC_ARCHIVE=LOCAL.zip run.sh --prepare-ui ABS_PRIVATE_EMPTY_DIR' >&2
}

private_empty_dir() (
  [[ -d "$1" && "$(stat -f '%u:%Lp' "$1")" == "$EUID:700" ]] || return 1
  shopt -s dotglob nullglob
  local entries=("$1"/*)
  [[ "${#entries[@]}" == 0 ]]
)

mode="${1:---offline}"
ui_dir=
case "$mode" in
  --offline|--device-self-test) [[ "$#" -le 1 ]] || { usage; exit 64; } ;;
  --device)
    [[ "$#" == 5 && "$2" == --authorize-device && "$3" == --standard-mic-mode ]] ||
      { usage; exit 64; }
    ;;
  --prepare-ui)
    [[ "$#" == 2 && "$2" == /* ]] || { usage; exit 64; }
    if ! ui_dir="$(cd -- "$2" && pwd -P)" || ! private_empty_dir "$ui_dir"; then
      echo 'UI output must be an existing empty directory owned by the current user with mode 0700.' >&2
      exit 64
    fi
    if [[ -z "${AFTELLE_OBSERVED_SDK:-}" && ! -f "${LIVEKIT_WEBRTC_ARCHIVE:-}" ]]; then
      echo 'UI preparation requires a local LIVEKIT_WEBRTC_ARCHIVE ZIP.' >&2
      exit 64
    fi
    ;;
  *) usage; exit 64 ;;
esac

probe_dir="$(cd "$(dirname "$0")" && pwd)"
scratch="$(mktemp -d "${TMPDIR:-/tmp}/aftelle-livekit-aec3.XXXXXX")"
trap 'rm -rf "$scratch"' EXIT
version=150.7871.08
checksum=008dbf8187843ab708afa44b65b8041d8ce8da99e530608cd85aa6ea3551529a
slice=LiveKitWebRTC.xcframework/macos-arm64_x86_64
framework_dir="$scratch/$slice"
library="$framework_dir/LiveKitWebRTC.framework/LiveKitWebRTC"
flags=()
if [[ -n "${AFTELLE_OBSERVED_SDK:-}" ]]; then
  if [[ "$mode" != --prepare-ui || "$AFTELLE_OBSERVED_SDK" != /* || -n "${LIVEKIT_WEBRTC_ARCHIVE:-}" ]]; then
    echo 'Select the observed SDK only for a DEBUG lab build, with no release ZIP.' >&2
    exit 64
  fi
  manifest="$AFTELLE_OBSERVED_SDK/build-manifest.txt"
  grep -Fxq "release=$version" "$manifest"
  grep -Fxq 'variant=observed' "$manifest"
  grep -Fxq 'webrtc_revision=7c1a802ab4e0d74f28ee997678346b3e753ef42a' "$manifest"
  source_framework="$AFTELLE_OBSERVED_SDK/LiveKitWebRTC.framework"
  source_digest="$(shasum -a 256 < "$source_framework/LiveKitWebRTC" | awk '{print $1}')"
  grep -Fxq "framework_sha256=$source_digest" "$manifest"
  mkdir -p "$framework_dir"
  ditto "$source_framework" "$framework_dir/LiveKitWebRTC.framework"
  nm -arch arm64 -gU "$library" > "$scratch/symbols.txt"
  for symbol in AftelleAec3ObservationStart AftelleAec3ObservationStop; do
    grep -Eq " _$symbol$" "$scratch/symbols.txt"
  done
  flags+=(-DAFTELLE_AEC3_LAB_OBSERVATION)
  if grep -Fxq 'playout_observation_abi=1' "$manifest"; then
    for symbol in AftellePlayoutObservationStart AftellePlayoutObservationStop AftellePlayoutObservationMixer; do
      grep -Eq " _$symbol$" "$scratch/symbols.txt"
    done
    flags+=(-DAFTELLE_AEC3_LAB_PLAYOUT)
  fi
  printf 'package=%s variant=observed framework_sha256=%s\n' "$version" "$source_digest"
else
  archive="${LIVEKIT_WEBRTC_ARCHIVE:-$scratch/LiveKitWebRTC.xcframework.zip}"
  if [[ -z "${LIVEKIT_WEBRTC_ARCHIVE:-}" ]]; then
    curl --fail --location --proto '=https' --retry 2 --output "$archive" \
      "https://github.com/livekit/webrtc-xcframework/releases/download/$version/LiveKitWebRTC.xcframework.zip"
  fi
  observed="$(shasum -a 256 < "$archive" | awk '{print $1}')"
  if [[ "$observed" != "$checksum" ]]; then
    echo "LiveKitWebRTC archive SHA-256 mismatch: $observed" >&2
    exit 1
  fi
  unzip -q "$archive" "$slice/LiveKitWebRTC.framework/*" -d "$scratch"
  printf 'package=%s archive_sha256=%s framework_sha256=%s\n' \
    "$version" "$observed" "$(shasum -a 256 < "$library" | awk '{print $1}')"
fi

sources=("$probe_dir/ProbeSupport.mm")
link_flags=(-framework LiveKitWebRTC -framework AVFoundation -framework Foundation)
rpath="$framework_dir"
if [[ "$mode" == --prepare-ui ]]; then rpath='@executable_path'; fi
if [[ "$mode" == --offline ]]; then
  sources+=("$probe_dir/Probe.mm")
else
  sources+=("$probe_dir/DeviceProbe.mm" "$probe_dir/DeviceRoute.mm" "$probe_dir/WaveFile.cpp")
  link_flags+=(-framework CoreAudio -framework AudioToolbox
    -Xlinker -sectcreate -Xlinker __TEXT -Xlinker __info_plist -Xlinker "$probe_dir/Info.plist")
fi

xcrun --sdk macosx clang++ -std=c++17 -mmacosx-version-min=13.0 -O2 -Wall -Wextra -Werror -Wno-unused-parameter -fobjc-arc \
  ${flags[@]+"${flags[@]}"} -F "$framework_dir" -Wl,-rpath,"$rpath" "${link_flags[@]}" "${sources[@]}" -o "$scratch/probe"

if [[ "$mode" == --prepare-ui ]]; then
  if ! private_empty_dir "$ui_dir"; then
    echo 'UI output directory changed during preparation.' >&2
    exit 64
  fi
  mv -n "$framework_dir/LiveKitWebRTC.framework" "$ui_dir/"
  mv -n "$scratch/probe" "$ui_dir/"
  if [[ -e "$framework_dir/LiveKitWebRTC.framework" || -e "$scratch/probe" ]]; then
    echo 'UI output appeared during preparation. Existing files were preserved.' >&2
    exit 1
  fi
  if [[ -n "${AFTELLE_OBSERVED_SDK:-}" ]]; then
    cp "$manifest" "$ui_dir/observation-build.txt"
    if grep -Fxq 'playout_observation_abi=1' "$manifest"; then
      touch "$ui_dir/playout-observation-build.txt"
    fi
  fi
  printf 'ui_helper=%s\nui_framework_image=%s\n' \
    "$ui_dir/probe" "$ui_dir/LiveKitWebRTC.framework/LiveKitWebRTC"
  exit
fi
if [[ "$mode" != --offline ]]; then
  "$scratch/probe" "$library" "$@"
  exit
fi

capture_path="$scratch/capture.pcm"
"$scratch/probe" "$library" "$capture_path"
if [[ -n "${PROBE_CAPTURE_FILE:-}" ]]; then
  # Export only a completed synthetic run and refuse to overwrite a destination.
  (set -o noclobber; cat "$capture_path" > "$PROBE_CAPTURE_FILE")
fi
