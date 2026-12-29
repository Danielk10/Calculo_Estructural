#!/usr/bin/env bash
# Draco 1.5.9 (compresión de mallas glTF 2.0 para OCCT TKDEGLTF y SceneView).
source "$(dirname "$0")/android.sh" "$@"

cmake -S "$src/draco" -B "$build/draco" "${cmake_args[@]}" \
  -DBUILD_SHARED_LIBS=ON \
  -DDRACO_TESTS=OFF \
  -DDRACO_TRANSCODER_SUPPORTED=OFF \
  -DCMAKE_PLATFORM_NO_VERSIONED_SONAME=ON

cmake --build "$build/draco" --parallel "$jobs"
cmake --install "$build/draco"

# Garantizar SONAME y archivo sin versión libdraco.so
if [[ -L "$prefix/lib/libdraco.so" ]]; then
  real="$(readlink -f "$prefix/lib/libdraco.so")"
  rm -f "$prefix/lib/libdraco.so"
  cp -a "$real" "$prefix/lib/libdraco.so"
fi
rm -f "$prefix/lib"/libdraco.so.*
test -f "$prefix/include/draco/compression/decode.h"
bash "$tools_dir/check-elf.sh" "$abi" "$prefix/lib/libdraco.so"
