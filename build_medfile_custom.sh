#!/data/data/com.termux/files/usr/bin/bash
set -euo pipefail

# ---------- Configuracion autocontenida ----------
# MEDfile 6.0.1 sobre HDF5 1.14.6, con Fortran, sin MPI ni tests.
export APP_PREFIX="${APP_PREFIX:-/data/data/com.diamon.civil/files/usr}"
export DESTDIR="${DESTDIR:-${DEST_DIR:-$HOME/fake_root}}"
export FAKE_USR="${FAKE_USR:-$DESTDIR$APP_PREFIX}"
export TMX_PREFIX="${TMX_PREFIX:-/data/data/com.termux/files/usr}"
JOBS="${JOBS:-$(nproc)}"

MED_VERSION="${MED_VERSION:-6.0.1}"
MED_TAG="${MED_TAG:-v6.0.1}"
MED_COMMIT="${MED_COMMIT:-2802c28811a11039da90071b938b5411e56c0ef6}"

log() {
  printf '\n=== %s ===\n' "$*"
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

verify_git_commit() {
  local repo="$1"
  local expected="$2"
  local actual
  actual="$(git -C "$repo" rev-parse HEAD)"
  [ "$actual" = "$expected" ] \
    || die "Commit inesperado en $repo: $actual (esperado $expected)."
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
need_cmd git cmake make clang clang++ gfortran pkg-config readelf nproc
need_file "$FAKE_USR/lib/libhdf5.so"
need_file "$FAKE_USR/lib/libhdf5_fortran.so"
need_file "$FAKE_USR/include/hdf5.h"

HDF5_MAJOR="$(awk '$1 == "#define" && $2 == "H5_VERS_MAJOR" {print $3; exit}' "$FAKE_USR/include/H5public.h")"
HDF5_MINOR="$(awk '$1 == "#define" && $2 == "H5_VERS_MINOR" {print $3; exit}' "$FAKE_USR/include/H5public.h")"
[ "$HDF5_MAJOR" = "1" ] && [ "$HDF5_MINOR" = "14" ] \
  || die "MED ${MED_VERSION} exige HDF5 1.14; encontrado ${HDF5_MAJOR}.${HDF5_MINOR}."

export CC="${CC:-clang}"
export CXX="${CXX:-clang++}"
export FC="${FC:-gfortran}"

export COMMON_CFLAGS="-fPIC -fPIE -Oz -ffile-prefix-map=$DESTDIR= -I$FAKE_USR/include -I$TMX_PREFIX/include"
export COMMON_CXXFLAGS="-fPIC -fPIE -Oz -ffile-prefix-map=$DESTDIR= -I$FAKE_USR/include -I$TMX_PREFIX/include"
export COMMON_FFLAGS="-fPIC -fPIE -Oz -fallow-argument-mismatch -Wno-error"

export BASE_LDFLAGS="-Wl,-z,max-page-size=16384 -Wl,-z,common-page-size=16384 -L$FAKE_USR/lib -L$TMX_PREFIX/lib"
export EXE_LDFLAGS="-pie $BASE_LDFLAGS"
export SHARED_LDFLAGS="$BASE_LDFLAGS"

export PKG_CONFIG_PATH="$FAKE_USR/lib/pkgconfig:$TMX_PREFIX/lib/pkgconfig:${PKG_CONFIG_PATH:-}"
export LD_LIBRARY_PATH="$FAKE_USR/lib:$TMX_PREFIX/lib:${LD_LIBRARY_PATH:-}"

log "Descargando MEDfile ${MED_VERSION}"
rm -rf "$HOME/med-${MED_VERSION}"
git clone --branch "$MED_TAG" --depth 1 \
  https://github.com/chennes/med.git "$HOME/med-${MED_VERSION}"
verify_git_commit "$HOME/med-${MED_VERSION}" "$MED_COMMIT"

MACRO_FILE="$HOME/med-${MED_VERSION}/config/cmake_files/medMacros.cmake"
need_file "$MACRO_FILE"

log "Parchando el chequeo estricto de version de HDF5 (major=1, minor=14)"
sed -i 's/IF (NOT HDF_VERSION_MAJOR_REF EQUAL 1 OR NOT HDF_VERSION_MINOR_REF EQUAL 14 OR NOT HDF_VERSION_RELEASE_REF GREATER_EQUAL 0)/IF (FALSE)/' \
  "$MACRO_FILE"
grep -q "IF (FALSE)" "$MACRO_FILE" \
  || die "El parche de medMacros.cmake no se aplico."

log "Configurando MEDfile"
rm -rf "$HOME/medfile-build"
mkdir -p "$HOME/medfile-build"
cd "$HOME/medfile-build" || die "No se pudo entrar en $HOME/medfile-build"
rm -rf ./*

cmake "$HOME/med-${MED_VERSION}" \
  -DCMAKE_INSTALL_PREFIX="$APP_PREFIX" \
  -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_C_COMPILER="$CC" \
  -DCMAKE_CXX_COMPILER="$CXX" \
  -DCMAKE_Fortran_COMPILER="$FC" \
  -DCMAKE_C_FLAGS="$COMMON_CFLAGS" \
  -DCMAKE_CXX_FLAGS="$COMMON_CXXFLAGS" \
  -DCMAKE_Fortran_FLAGS="$COMMON_FFLAGS" \
  -DCMAKE_SHARED_LINKER_FLAGS="$SHARED_LDFLAGS" \
  -DCMAKE_EXE_LINKER_FLAGS="$EXE_LDFLAGS" \
  -DCMAKE_PREFIX_PATH="$FAKE_USR;$TMX_PREFIX" \
  -DHDF5_ROOT_DIR="$FAKE_USR" \
  -DHDF5_INCLUDE_DIRS="$FAKE_USR/include" \
  -DHDF5_INCLUDE_DIR="$FAKE_USR/include" \
  -DHDF5_LIBRARY="$FAKE_USR/lib/libhdf5.so" \
  -DHDF5_Fortran_LIBRARY="$FAKE_USR/lib/libhdf5_fortran.so" \
  -DHDF5_Fortran_INCLUDE_DIR="$FAKE_USR/include" \
  -DMEDFILE_BUILD_TESTS=OFF \
  -DMEDFILE_BUILD_SHARED_LIBS=ON \
  -DMEDFILE_BUILD_PYTHON=OFF \
  -DMEDFILE_INSTALL_DOC=OFF \
  -DBUILD_SHARED_LIBS=ON

log "Compilando MEDfile con $JOBS nucleos"
cmake --build . --parallel "$JOBS"

log "Instalando MEDfile en fake_root"
DESTDIR="$DESTDIR" cmake --install .

log "Verificando la instalacion"
need_file "$FAKE_USR/lib/libmedC.so"
need_file "$FAKE_USR/lib/libmedfwrap.so"
need_file "$FAKE_USR/include/med.h"
check_elf_16k "$FAKE_USR/lib/libmedC.so"
check_elf_16k "$FAKE_USR/lib/libmedfwrap.so"

readelf -d "$FAKE_USR/lib/libmedC.so" | grep NEEDED || true

log "MEDfile ${MED_VERSION} instalado y verificado en $FAKE_USR"
