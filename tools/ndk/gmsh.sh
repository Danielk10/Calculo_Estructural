#!/usr/bin/env bash
# Gmsh 5.0.0 con Open CASCADE 8.0.2, HDF5 1.14.6, MED 6.0.1, OpenBLAS y
# compiler-rt para resolver símbolos de números complejos (__muldc3/__mulsc3).
source "$(dirname "$0")/android.sh" "$@"
for dep in "$prefix/lib/libopenblas.so" "$prefix/lib/libhdf5.so" \
           "$prefix/lib/libhdf5_hl.so" "$prefix/lib/libmedC.so" \
           "$prefix/lib/libTKernel.so" "$prefix/lib/libTKBRep.so" \
           "$prefix/lib/libTKDESTEP.so"; do
  test -s "$dep" || { echo "Falta dependencia: $dep" >&2; exit 1; }
done

rt_builtins="$("$CC" -rtlib=compiler-rt -print-libgcc-file-name 2>/dev/null || true)"
test -s "$rt_builtins" || { echo "No se encontró compiler-rt builtins para $abi" >&2; exit 1; }
rt_ldflags="-Wl,--push-state,--whole-archive,$rt_builtins,--pop-state"

cmake -S "$src/gmsh" -B "$build/gmsh" "${cmake_args[@]}" \
  -DCMAKE_C_FLAGS="$flags -O2 -I$prefix/include" \
  -DCMAKE_CXX_FLAGS="$flags -O2 -I$prefix/include" \
  -DCMAKE_SHARED_LINKER_FLAGS="$ldflags -L$prefix/lib $rt_ldflags" \
  -DCMAKE_MODULE_LINKER_FLAGS="$ldflags -L$prefix/lib $rt_ldflags" \
  -DCMAKE_EXE_LINKER_FLAGS="$ldflags -L$prefix/lib $rt_ldflags" \
  -DCASROOT="$prefix" \
  -DHDF5_ROOT="$prefix" \
  -DHDF5_NO_FIND_PACKAGE_CONFIG_FILE=ON \
  -DHDF5_INCLUDE_DIR="$prefix/include" \
  -DHDF5_LIBRARY="$prefix/lib/libhdf5.so" \
  -DHDF5_HL_LIBRARY="$prefix/lib/libhdf5_hl.so" \
  -DHDF5_C_LIBRARY="$prefix/lib/libhdf5.so" \
  -DMEDFILE_ROOT_DIR="$prefix" \
  -DMEDFILE_INCLUDE_DIR="$prefix/include" \
  -DMEDFILE_LIBRARY="$prefix/lib/libmedC.so" \
  -DENABLE_FLTK=OFF \
  -DENABLE_OPENGL=OFF \
  -DENABLE_MPI=OFF \
  -DENABLE_OPENMP=OFF \
  -DENABLE_CGNS=OFF \
  -DENABLE_BUILD_SHARED=ON \
  -DENABLE_BUILD_DYNAMIC=ON \
  -DENABLE_NETGEN=ON \
  -DENABLE_MED=ON \
  -DENABLE_OCC=ON \
  -DENABLE_OCC_CAF=ON \
  -DENABLE_VOROPP=ON \
  -DENABLE_PRIVATE_API=ON \
  -DENABLE_TESTS=OFF \
  -DENABLE_BLAS_LAPACK=ON \
  -DBLAS_LIBRARIES="$prefix/lib/libopenblas.so" \
  -DLAPACK_LIBRARIES="$prefix/lib/libopenblas.so"

cmake --build "$build/gmsh" --parallel "$jobs"
cmake --install "$build/gmsh"

test -s "$prefix/lib/libgmsh.so"
test -s "$prefix/include/gmsh.h"
test -x "$prefix/bin/gmsh"
if [[ -f "$prefix/lib/gmsh.py" ]]; then
  python3 - "$prefix/lib/gmsh.py" <<'PY'
import sys
p = sys.argv[1]
txt = open(p, "r", encoding="utf-8").read()
txt = txt.replace('libname = "libgmsh.so.5.0"', 'libname = "libgmsh.so"')
anchor = "possible_libpaths = ["
extra = '([os.path.join(os.environ["ANDROID_NATIVE_LIB_DIR"], libname)] if os.environ.get("ANDROID_NATIVE_LIB_DIR") else []) + ['
if "ANDROID_NATIVE_LIB_DIR" not in txt and anchor in txt:
    txt = txt.replace(anchor, "possible_libpaths = " + extra, 1)
open(p, "w", encoding="utf-8").write(txt)
PY
  mkdir -p "$prefix/lib/python3.11/site-packages"
  install -m 644 "$prefix/lib/gmsh.py" "$prefix/lib/python3.11/site-packages/gmsh.py"
fi
if "$bin/llvm-nm" -D --undefined-only "$prefix/lib/libgmsh.so" | grep -qE '__muldc3|__mulsc3'; then
  echo "libgmsh.so dejó __muldc3/__mulsc3 sin resolver" >&2; exit 1
fi
bash "$tools_dir/check-elf.sh" "$abi" "$prefix/lib/libgmsh.so" "$prefix/bin/gmsh"
