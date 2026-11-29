#!/usr/bin/env bash
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd -P)
scratch=$(mktemp -d)
trap 'rm -rf -- "$scratch"' EXIT
include="$scratch/modules/audio_processing/aec3"
mkdir -p "$include"
cp "$here/Trace.h" "$include/aftelle_trace.h"
cp "$here/TraceInternal.h" "$include/aftelle_trace_internal.h"
"${CXX:-c++}" -std=c++20 -Wall -Wextra -Werror -pedantic -I "$scratch" \
  "$here/TraceTest.cc" -o "$scratch/trace_test"
"$scratch/trace_test"
