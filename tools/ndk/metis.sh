#!/usr/bin/env bash
# METIS 5.1.0 con índices de 64 bits, como exige Code_Aster 17.6.
source "$(dirname "$0")/android.sh" "$@"
cmake -S "$src/metis" -B "$build/metis" "${cmake_args[@]}" \
  -DGKLIB_PATH="$src/metis/GKlib" -DSHARED=1 -DMETIS_INSTALL=ON \
  -DHAVE_EXECINFO_H=OFF -DHAVE_THREADLOCALSTORAGE=1 \
  -DCMAKE_C_FLAGS_RELEASE="-O2 -DNDEBUG"
cmake --build "$build/metis" --parallel "$jobs"
cmake --install "$build/metis"
test -s "$prefix/lib/libmetis.so"
test -s "$prefix/include/metis.h"
grep -Eq '^#define[[:space:]]+IDXTYPEWIDTH[[:space:]]+64' "$prefix/include/metis.h" \
  || { echo "metis.h no está configurado con IDXTYPEWIDTH=64" >&2; exit 1; }
"$bin/llvm-nm" -D --defined-only "$prefix/lib/libmetis.so" > "$build/metis/exports"
for sym in METIS_PartGraphKway METIS_NodeND METIS_SetDefaultOptions; do
  grep -q " $sym$" "$build/metis/exports" \
    || { echo "Falta el símbolo $sym en libmetis.so" >&2; exit 1; }
done
