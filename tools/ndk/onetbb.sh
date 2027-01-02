#!/usr/bin/env bash
# oneTBB 2023.2.0 (paralelismo nativo para OCCT 8.0.2).
source "$(dirname "$0")/android.sh" "$@"

rm -rf "$build/onetbb"
tbb_ldflags="$ldflags -Wl,--undefined-version"
cmake -S "$src/onetbb" -B "$build/onetbb" "${cmake_args[@]}" \
  -DBUILD_SHARED_LIBS=ON \
  -DTBB_TEST=OFF \
  -DTBB_EXAMPLES=OFF \
  -DTBB_STRICT=OFF \
  -DTCM_BUILD=OFF \
  -DCMAKE_SHARED_LINKER_FLAGS="$tbb_ldflags" \
  -DCMAKE_EXE_LINKER_FLAGS="$tbb_ldflags" \
  -DCMAKE_PLATFORM_NO_VERSIONED_SONAME=ON

cmake --build "$build/onetbb" --parallel "$jobs"
cmake --install "$build/onetbb"

# Normalizar symlinks versionados a .so planos sin versión
for base in libtbb libtbbmalloc libtbbmalloc_proxy; do
  if [[ -L "$prefix/lib/$base.so" ]]; then
    real="$(readlink -f "$prefix/lib/$base.so")"
    rm -f "$prefix/lib/$base.so"
    cp -a "$real" "$prefix/lib/$base.so"
  fi
  rm -f "$prefix/lib/$base.so."*
done

test -f "$prefix/include/tbb/tbb.h"
bash "$tools_dir/check-elf.sh" "$abi" "$prefix/lib/libtbb.so" "$prefix/lib/libtbbmalloc.so"
