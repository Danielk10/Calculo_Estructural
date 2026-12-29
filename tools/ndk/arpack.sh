#!/usr/bin/env bash
# ARPACK-NG 3.9.1 estático enlazado contra OpenBLAS Android (gfortran-16 + NDK r30).
source "$(dirname "$0")/fortran.sh" "$@"

test -s "$prefix/lib/libopenblas.so" || { echo "Falta libopenblas.so" >&2; exit 1; }

cmake -S "$src/arpack" -B "$build/arpack" "${cmake_args[@]}" \
  -DCMAKE_Fortran_COMPILER="$FC" \
  -DCMAKE_Fortran_FLAGS="-fPIC -O2 -fallow-argument-mismatch -w" \
  -DBLAS_LIBRARIES="$prefix/lib/libopenblas.so" \
  -DLAPACK_LIBRARIES="$prefix/lib/libopenblas.so" \
  -DBUILD_SHARED_LIBS=OFF \
  -DEXAMPLES=OFF \
  -DTESTS=OFF

cmake --build "$build/arpack" --parallel "$jobs"
cmake --install "$build/arpack"

test -s "$prefix/lib/libarpack.a"
