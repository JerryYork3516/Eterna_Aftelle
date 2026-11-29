#!/usr/bin/env bash
set -euo pipefail
umask 077

here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../.." && pwd)"
if [[ -z "${LIVEKIT_WEBRTC_ARCHIVE:-}" && -z "${AFTELLE_OBSERVED_SDK:-}" ]]; then
  echo 'Set LIVEKIT_WEBRTC_ARCHIVE to the fixed release ZIP or AFTELLE_OBSERVED_SDK to the rebuilt observed SDK.' >&2
  exit 64
fi

output="$(mktemp -d "${TMPDIR:-/tmp}/aftelle-livekit-lab.XXXXXX")"
mkdir -m 700 "$output/probe-stage"
"$here/run.sh" --prepare-ui "$output/probe-stage"
if ! xcodebuild -project "$root/apps/macos/Aftelle/Aftelle.xcodeproj" -scheme Aftelle \
    -configuration Debug -destination 'platform=macOS' -derivedDataPath "$output/build" \
    CODE_SIGNING_ALLOWED=NO PRODUCT_NAME=AftelleLiveKitAEC3Lab \
    PRODUCT_BUNDLE_IDENTIFIER=com.eterna.aftelle.LiveKitAEC3Lab \
    'OTHER_SWIFT_FLAGS=$(inherited) -D APPLE_NATIVE_VOICE_P4_DEVICE_AUTHORIZED -D APPLE_NATIVE_VOICE_ACOUSTIC_EVIDENCE_AUTHORIZED -D NATIVE_VOICE_LIVEKIT_AEC3' \
    build >"$output/build.log" 2>&1; then
  tail -80 "$output/build.log" >&2
  exit 1
fi

bundle="$output/build/Build/Products/Debug/AftelleLiveKitAEC3Lab.app"
helper="$bundle/Contents/Resources/LiveKitProbe"
mv "$output/probe-stage" "$helper"
cat >"$output/app.entitlements" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
    <key>com.apple.security.app-sandbox</key><true/>
    <key>com.apple.security.device.audio-input</key><true/>
    <key>com.apple.security.files.user-selected.read-write</key><true/>
</dict></plist>
PLIST
cat >"$output/probe.entitlements" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
    <key>com.apple.security.app-sandbox</key><true/>
    <key>com.apple.security.inherit</key><true/>
</dict></plist>
PLIST
codesign --force --sign - "$helper/LiveKitWebRTC.framework"
codesign --force --sign - --entitlements "$output/probe.entitlements" "$helper/probe"
codesign --force --sign - --entitlements "$output/app.entitlements" "$bundle"
codesign --verify --strict --deep "$bundle"
printf 'lab_application=%s\n' "$bundle"
