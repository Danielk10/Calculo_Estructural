#!/usr/bin/env bash
source "$(dirname "$0")/android.sh" "$@"
case "$abi" in
  arm64-v8a) core=ARMV8 ;;
  armeabi-v7a) core=ARMV7 ;;
  x86_64) core=NEHALEM ;;
  x86) core=ATOM ;;
  riscv64) core=RISCV64_GENERIC ;;
esac
# OpenBLAS usa pthreads (USE_OPENMP=OFF), igual que el script original, y
# NUM_THREADS debe cubrir teléfonos de 8 núcleos aunque se compile en un equipo
# con menos; en ejecución se ajusta con OPENBLAS_NUM_THREADS.
threads="${OPENBLAS_MAX_THREADS:-$(nproc)}"
if [ "$threads" -lt 8 ]; then threads=8; fi
# La distribución de OpenBLAS incluye LAPACK traducida a C y la interfaz
# Fortran. Esta variante no arrastra otra copia del runtime de Fortran.
cmake -S "$src/openblas" -B "$build/blas" "${cmake_args[@]}" \
  -DTARGET="$core" -DCMAKE_C_FLAGS_RELEASE="-O2 -DNDEBUG" -DBUILD_SHARED_LIBS=ON \
  -DBUILD_STATIC_LIBS=OFF -DBUILD_TESTING=OFF -DNOFORTRAN=ON -DNO_LAPACK=OFF \
  -DNO_LAPACKE=OFF -DINTERFACE64=OFF -DUSE_THREAD=ON -DNUM_THREADS="$threads" \
  -DUSE_OPENMP=OFF -DDYNAMIC_ARCH=OFF -DNO_AFFINITY=ON
cmake --build "$build/blas" --parallel "$jobs"
cmake --install "$build/blas"
test -f "$prefix/lib/libopenblas.so"
"$bin/llvm-nm" -D --defined-only "$prefix/lib/libopenblas.so" > "$build/blas/exports"
for sym in dgemm_ dgesv_ zgesv_ sgemm_ cblas_dgemm LAPACKE_dgesv; do
  grep -q " $sym$" "$build/blas/exports" || { echo "Falta $sym" >&2; exit 1; }
done
