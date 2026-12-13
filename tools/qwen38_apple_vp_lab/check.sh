#!/bin/bash
set -euo pipefail

lab_dir=$(cd "$(dirname "$0")" && pwd)
build_dir=$(mktemp -d "${TMPDIR:-/tmp}/qwen38-apple-vp.XXXXXX")
trap 'rm -rf "$build_dir"' EXIT

swiftc -D DEBUG -warnings-as-errors -module-cache-path "$build_dir/module-cache" \
    "$lab_dir/WireProfile.swift" "$lab_dir/WireProfileTests.swift" \
    -o "$build_dir/wire-profile-tests"
"$build_dir/wire-profile-tests"

swiftc -O -parse-as-library -module-cache-path "$build_dir/module-cache" \
    -emit-object "$lab_dir/WireProfile.swift" -o "$build_dir/release.o"
symbols=$(nm "$build_dir/release.o")
if [[ "$symbols" == *Qwen38AppleVPWireProfile* ]]; then
    echo 'Qwen3.8 experiment leaked into the non-DEBUG object.' >&2
    exit 1
fi
echo 'Qwen3.8 profile is absent from the non-DEBUG object.'
