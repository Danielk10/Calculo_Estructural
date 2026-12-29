#!/usr/bin/env bash
# MED 6.0.1 con libmedC.so, libmedfwrap.so, libmed.so, herramientas (mdump)
# y enlaces Python (SWIG) cuando SWIG está disponible.
source "$(dirname "$0")/fortran.sh" "$@"
for dep in "$prefix/lib/libhdf5.so" "$prefix/lib/libgfortran.so" \
           "$prefix/lib/libpython3_11.so"; do
  test -s "$dep" || { echo "Falta dependencia: $dep" >&2; exit 1; }
done
hostpy="$work/host/py311/bin/python3.11"
build_py=OFF
if command -v swig >/dev/null 2>&1; then
  build_py=ON
fi

# MED 6.0.1 usa med_int de 4 bytes (int) en todas las ABI (32 y 64 bits),
# coherente con ASTER_MED_INT_SIZE=4 y el script de referencia.
cmake -S "$src/med" -B "$build/med" "${cmake_args[@]}" \
  -DCMAKE_Fortran_COMPILER="$FC" \
  -DCMAKE_Fortran_FLAGS="-fPIC -O2 -fallow-argument-mismatch" \
  -DCMAKE_C_FLAGS="$flags -O2 -I$prefix/include" \
  -DCMAKE_CXX_FLAGS="$flags -O2 -I$prefix/include" \
  -DCMAKE_SHARED_LINKER_FLAGS="$ldflags -L$prefix/lib" \
  -DCMAKE_MODULE_LINKER_FLAGS="$ldflags -L$prefix/lib" \
  -DCMAKE_EXE_LINKER_FLAGS="$ldflags -L$prefix/lib" \
  -DMED_MEDINT_TYPE=int \
  -DHDF5_ROOT_DIR="$prefix" \
  -DHDF5_INCLUDE_DIRS="$prefix/include" \
  -DHDF5_C_LIBRARIES="$prefix/lib/libhdf5.so" \
  -DMEDFILE_BUILD_SHARED_LIBS=ON \
  -DMEDFILE_BUILD_STATIC_LIBS=OFF \
  -DMEDFILE_BUILD_TESTS=OFF \
  -DMEDFILE_INSTALL_DOC=OFF \
  -DMEDFILE_BUILD_PYTHON="$build_py" \
  -DPYTHON_EXECUTABLE="$hostpy" \
  -DPYTHON_INCLUDE_DIR="$prefix/include/python3.11" \
  -DPYTHON_LIBRARY="$prefix/lib/libpython3_11.so"

cmake --build "$build/med" --parallel "$jobs"
cmake --install "$build/med"

for f in "$prefix/lib/libmedC.so" "$prefix/lib/libmedfwrap.so" \
         "$prefix/lib/libmed.so" "$prefix/include/med.h"; do
  test -s "$f" || { echo "Falta $f" >&2; exit 1; }
done
test -x "$prefix/bin/mdump" || test -x "$prefix/bin/mdump4" \
  || { echo "Falta mdump en $prefix/bin" >&2; exit 1; }
bash "$tools_dir/check-elf.sh" "$abi" \
  "$prefix/lib/libmedC.so" "$prefix/lib/libmedfwrap.so" "$prefix/lib/libmed.so"
if [[ "$build_py" == "ON" ]]; then
  medpy="$prefix/lib/python3.11/site-packages/med"
  test -s "$medpy/__init__.py" || { echo "Falta paquete Python med" >&2; exit 1; }
  bash "$tools_dir/check-elf.sh" "$abi" $(find "$medpy" -name '*.so')
fi
