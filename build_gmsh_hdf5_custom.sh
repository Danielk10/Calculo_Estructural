#!/data/data/com.termux/files/usr/bin/bash
set -euo pipefail

# ---------- Configuracion autocontenida ----------
# Gmsh 4.15.2 con OCCT, HDF5, MED, CGNS (si esta disponible), BLAS/LAPACK,
# Voro++ (si esta en contrib), Private API y OpenMP (si libomp esta disponible).
export APP_PREFIX="${APP_PREFIX:-/data/data/com.diamon.civil/files/usr}"
export DESTDIR="${DESTDIR:-${DEST_DIR:-$HOME/fake_root}}"
export FAKE_USR="${FAKE_USR:-$DESTDIR$APP_PREFIX}"
export TMX_PREFIX="${TMX_PREFIX:-/data/data/com.termux/files/usr}"
JOBS="${JOBS:-$(nproc)}"

GMSH_VERSION="${GMSH_VERSION:-4.15.2}"
GMSH_REF="${GMSH_REF:-gmsh_4_15_2}"
GMSH_COMMIT="${GMSH_COMMIT:-657c8e915f60405e6cad0c8ec7faf812bfff1a60}"

log() {
  printf '\n=== %s ===\n' "$*"
}

warn() {
  printf 'ADVERTENCIA: %s\n' "$*" >&2
}

die() {
  printf 'ERROR: %s\n' "$*" >&2
  exit 1
}

need_cmd() {
  local cmd
  for cmd in "$@"; do
    command -v "$cmd" >/dev/null 2>&1 \
      || die "Falta '$cmd' en PATH. Instala los prerrequisitos antes de continuar."
  done
}

need_file() {
  [ -e "$1" ] || die "Falta el archivo: $1"
}

check_elf_16k() {
  local file="$1"
  local align count=0

  need_file "$file"
  while read -r align; do
    [ -n "$align" ] || continue
    count=$((count + 1))
    if (( align < 16384 )); then
      die "$file tiene un segmento LOAD con alineacion $((align)) < 16384."
    fi
  done < <(readelf -lW "$file" | awk '$1 == "LOAD" {print $NF}')

  [ "$count" -gt 0 ] || die "No se encontraron segmentos LOAD en $file."
  echo "OK: $file alineado a 16 KB ($count segmentos LOAD)."
}

save_build_env() {
  local name="${1:-$(basename "$0" .sh)}"
  local outdir="${BUILD_ENV_DIR:-$HOME/aster_build_env}"
  local out="$outdir/${name}.env"

  mkdir -p "$outdir" || return 0
  {
    echo "# Entorno de build: $name"
    echo "# Fecha UTC: $(date -u +%Y-%m-%dT%H:%M:%SZ)"
    echo "# Gmsh: $GMSH_VERSION"
    echo "export GMSH_REF=\"$GMSH_REF\""
    echo "export GMSH_COMMIT=\"$GMSH_COMMIT\""
    echo "export GMSH_CGNS=\"${GMSH_CGNS:-}\""
    echo "export GMSH_OPENMP=\"${GMSH_OPENMP:-}\""
    local v
    for v in APP_PREFIX DESTDIR FAKE_USR TMX_PREFIX JOBS CC CXX FC \
             CFLAGS CXXFLAGS FFLAGS CPPFLAGS LDFLAGS PKG_CONFIG_PATH \
             LD_LIBRARY_PATH PATH; do
      if [ -n "${!v:-}" ]; then
        printf 'export %s=%q\n' "$v" "${!v}"
      fi
    done
  } > "$out" 2>/dev/null || return 0
  echo "Entorno de build guardado en $out"
  return 0
}

trap 'save_build_env' EXIT

cd "$HOME" || die "No se pudo entrar en $HOME."

# No se ejecuta "pkg update" ni se instala nada automaticamente.
need_cmd git cmake make clang clang++ gfortran pkg-config readelf nm nproc
need_file "$FAKE_USR/lib/libopenblas.so"
need_file "$FAKE_USR/include/cblas.h"
need_file "$FAKE_USR/lib/libhdf5.so"
need_file "$FAKE_USR/lib/libhdf5_hl.so"
need_file "$FAKE_USR/include/hdf5.h"
need_file "$FAKE_USR/lib/libmedC.so"
need_file "$FAKE_USR/include/med.h"
need_file "$FAKE_USR/lib/libTKernel.so"
need_file "$FAKE_USR/lib/libTKBRep.so"
need_file "$FAKE_USR/lib/libTKTopAlgo.so"

export CC="${CC:-clang}"
export CXX="${CXX:-clang++}"
export FC="${FC:-gfortran}"

export COMMON_CFLAGS="-fPIC -fPIE -O2 -ffile-prefix-map=$DESTDIR= -I$FAKE_USR/include -I$TMX_PREFIX/include"
export COMMON_CXXFLAGS="$COMMON_CFLAGS"
export COMMON_FFLAGS="-fPIC -fPIE -O2 -fallow-argument-mismatch -Wno-error"
export BASE_LDFLAGS="-Wl,-z,max-page-size=16384 -Wl,-z,common-page-size=16384 -L$FAKE_USR/lib -L$TMX_PREFIX/lib"

# Gmsh usa std::complex y el backend emite llamadas a __muldc3/__mulsc3, que
# solo existen en compiler-rt. Sin este archivo la shared library queda con
# simbolos sin resolver y Android falla al cargarla:
#   cannot locate symbol "__muldc3" referenced by libgmsh.so
RT_BUILTINS="$(clang -rtlib=compiler-rt -print-libgcc-file-name 2>/dev/null || true)"
if [ ! -f "$RT_BUILTINS" ]; then
  RT_BUILTINS="$(find "$TMX_PREFIX/lib/clang" -name 'libclang_rt.builtins-*-android.a' 2>/dev/null | head -n 1)"
fi
if [ -n "$RT_BUILTINS" ] && [ -f "$RT_BUILTINS" ]; then
  log "Enlazando compiler-rt builtins: $RT_BUILTINS"
  RT_LDFLAGS="-Wl,--push-state,--whole-archive,$RT_BUILTINS,--pop-state"
else
  warn "No se encontro libclang_rt.builtins para aarch64; libgmsh podria quedar con __muldc3 sin resolver."
  RT_LDFLAGS=""
fi

export EXE_LDFLAGS="-pie $BASE_LDFLAGS $RT_LDFLAGS"
export SHARED_LDFLAGS="$BASE_LDFLAGS $RT_LDFLAGS"
export PKG_CONFIG_PATH="$FAKE_USR/lib/pkgconfig:$TMX_PREFIX/lib/pkgconfig:${PKG_CONFIG_PATH:-}"
export LD_LIBRARY_PATH="$FAKE_USR/lib:$TMX_PREFIX/lib:${LD_LIBRARY_PATH:-}"

# CGNS es opcional: si no esta instalado, Gmsh se compila sin CGNS.
if [ -f "$FAKE_USR/lib/libcgns.so" ] && [ -f "$FAKE_USR/include/cgns.h" ]; then
  GMSH_CGNS="ON"
  log "CGNS detectado en $FAKE_USR; se habilita en Gmsh"
else
  GMSH_CGNS="OFF"
  warn "CGNS no esta instalado en $FAKE_USR; Gmsh se compilara sin CGNS."
fi

# OpenMP en C/C++ requiere libomp; gfortran usa libgomp.
if [ -f "$TMX_PREFIX/lib/libomp.so" ] || [ -f "$FAKE_USR/lib/libomp.so" ]; then
  GMSH_OPENMP="ON"
  log "libomp detectado; se habilita OpenMP en Gmsh"
else
  GMSH_OPENMP="OFF"
  warn "libomp no esta disponible; Gmsh se compilara sin OpenMP en C/C++."
fi

log "Descargando Gmsh $GMSH_REF"
rm -rf "$HOME/gmsh"
git clone --branch "$GMSH_REF" --depth 1 \
  https://gitlab.onelab.info/gmsh/gmsh.git "$HOME/gmsh"
cd "$HOME/gmsh" || die "No se pudo entrar en $HOME/gmsh"
ACTUAL_COMMIT="$(git rev-parse HEAD)"
[ "$ACTUAL_COMMIT" = "$GMSH_COMMIT" ] \
  || die "Commit inesperado de Gmsh: $ACTUAL_COMMIT (esperado $GMSH_COMMIT)."

log "Configurando Gmsh con CMake para Termux/Android"
mkdir -p build
cd build || die "No se pudo entrar en $HOME/gmsh/build"
rm -rf ./*

cmake .. \
  -DCMAKE_INSTALL_PREFIX="$APP_PREFIX" \
  -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_C_COMPILER="$CC" \
  -DCMAKE_CXX_COMPILER="$CXX" \
  -DCMAKE_Fortran_COMPILER="$FC" \
  -DCMAKE_C_FLAGS="$COMMON_CFLAGS" \
  -DCMAKE_CXX_FLAGS="$COMMON_CXXFLAGS" \
  -DCMAKE_Fortran_FLAGS="$COMMON_FFLAGS" \
  -DCMAKE_SHARED_LINKER_FLAGS="$SHARED_LDFLAGS" \
  -DCMAKE_MODULE_LINKER_FLAGS="$SHARED_LDFLAGS" \
  -DCMAKE_EXE_LINKER_FLAGS="$EXE_LDFLAGS" \
  -DCMAKE_PREFIX_PATH="$FAKE_USR;$TMX_PREFIX" \
  -DCMAKE_POLICY_VERSION_MINIMUM=3.5 \
  -DCASROOT="$FAKE_USR" \
  -DHDF5_ROOT="$FAKE_USR" \
  -DHDF5_NO_FIND_PACKAGE_CONFIG_FILE=ON \
  -DHDF5_INCLUDE_DIR="$FAKE_USR/include" \
  -DHDF5_LIBRARY="$FAKE_USR/lib/libhdf5.so" \
  -DHDF5_HL_LIBRARY="$FAKE_USR/lib/libhdf5_hl.so" \
  -DHDF5_C_LIBRARY="$FAKE_USR/lib/libhdf5.so" \
  -DMEDFILE_ROOT_DIR="$FAKE_USR" \
  -DMEDFILE_INCLUDE_DIR="$FAKE_USR/include" \
  -DMEDFILE_LIBRARY="$FAKE_USR/lib/libmedC.so" \
  -DENABLE_BLAS_LAPACK=ON \
  -DBLAS_LIBRARIES="$FAKE_USR/lib/libopenblas.so" \
  -DLAPACK_LIBRARIES="$FAKE_USR/lib/libopenblas.so" \
  -DENABLE_OCC=ON \
  -DENABLE_MED=ON \
  -DENABLE_NETGEN=ON \
  -DENABLE_CGNS="$GMSH_CGNS" \
  -DENABLE_OPENMP="$GMSH_OPENMP" \
  -DENABLE_VOROPP=ON \
  -DENABLE_PRIVATE_API=ON \
  -DENABLE_BUILD_DYNAMIC=ON \
  -DENABLE_BUILD_SHARED=ON \
  -DENABLE_FLTK=OFF \
  -DENABLE_OPENGL=OFF \
  -DENABLE_MPI=OFF

log "Compilando Gmsh con $JOBS nucleos"
cmake --build . --parallel "$JOBS"

log "Instalando Gmsh en fake_root"
DESTDIR="$DESTDIR" cmake --install .

log "Verificando la instalacion"
need_file "$FAKE_USR/lib/libgmsh.so"
need_file "$FAKE_USR/include/gmsh.h"
[ -x "$FAKE_USR/bin/gmsh" ] || die "No se genero $FAKE_USR/bin/gmsh."
check_elf_16k "$FAKE_USR/lib/libgmsh.so"
check_elf_16k "$FAKE_USR/bin/gmsh"

# Verifica que no queden simbolos de compiler-rt sin resolver en libgmsh.
if nm -D --undefined-only "$FAKE_USR/lib/libgmsh.so" \
    | grep -qE '__muldc3|__mulsc3'; then
  die "libgmsh.so dejo __muldc3/__mulsc3 sin resolver. Revisa RT_BUILTINS."
fi

log "Dependencias directas de libgmsh.so"
readelf -d "$FAKE_USR/lib/libgmsh.so" | grep NEEDED || true

log "Modulos enlazados en libgmsh.so"
readelf -d "$FAKE_USR/lib/libgmsh.so" | grep -Ei 'hdf5|medc|TK|gomp|omp|cgns|openblas' || true

log "Version de Gmsh"
"$FAKE_USR/bin/gmsh" --version || warn "No se pudo ejecutar gmsh --version."

log "Gmsh ${GMSH_VERSION} instalado y verificado en $FAKE_USR"
