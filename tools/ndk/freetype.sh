#!/usr/bin/env bash
# FreeType 2.13.3 nativo Android NDK r30 (sin X11/HarfBuzz/Termux) para OCCT y VTK.
source "$(dirname "$0")/android.sh" "$@"

cmake -S "$src/freetype" -B "$build/freetype" "${cmake_args[@]}" \
  -DBUILD_SHARED_LIBS=ON \
  -DFT_REQUIRE_ZLIB=ON \
  -DFT_DISABLE_BZIP2=ON \
  -DFT_DISABLE_PNG=ON \
  -DFT_DISABLE_HARFBUZZ=ON \
  -DFT_DISABLE_BROTLI=ON \
  -DCMAKE_PLATFORM_NO_VERSIONED_SONAME=ON

cmake --build "$build/freetype" --parallel "$jobs"
cmake --install "$build/freetype"

if [[ -L "$prefix/lib/libfreetype.so" ]]; then
  real="$(readlink -f "$prefix/lib/libfreetype.so")"
  rm -f "$prefix/lib/libfreetype.so"
  cp -a "$real" "$prefix/lib/libfreetype.so"
fi
rm -f "$prefix/lib"/libfreetype.so.*

test -f "$prefix/include/freetype2/ft2build.h"
bash "$tools_dir/check-elf.sh" "$abi" "$prefix/lib/libfreetype.so"
