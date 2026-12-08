#!/data/data/com.termux/files/usr/bin/bash
set -euo pipefail

# ---------- Configuracion autocontenida ----------
# HDF5 1.14.6 con HL, C++, Fortran, zlib y SZIP (libaec) para fake_root.
export APP_PREFIX="${APP_PREFIX:-/data/data/com.diamon.civil/files/usr}"
export DESTDIR="${DESTDIR:-${DEST_DIR:-$HOME/fake_root}}"
export FAKE_USR="${FAKE_USR:-$DESTDIR$APP_PREFIX}"
export TMX_PREFIX="${TMX_PREFIX:-/data/data/com.termux/files/usr}"
JOBS="${JOBS:-$(nproc)}"

HDF5_VERSION="${HDF5_VERSION:-1.14.6}"
HDF5_TAG="${HDF5_TAG:-hdf5_1.14.6}"
HDF5_COMMIT="${HDF5_COMMIT:-7bf340440909d468dbb3cf41f0ea0d87f5050cea}"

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
need_file "$FAKE_USR/lib/libaec.so"
need_file "$FAKE_USR/lib/libsz.so"
need_file "$FAKE_USR/include/szlib.h"

mkdir -p "$FAKE_USR/lib" "$FAKE_USR/include"

log "Descargando HDF5 ${HDF5_VERSION}"
rm -rf "$HOME/hdf5"
git clone --branch "$HDF5_TAG" --depth 1 \
  https://github.com/HDFGroup/hdf5.git "$HOME/hdf5"
verify_git_commit "$HOME/hdf5" "$HDF5_COMMIT"
cd "$HOME/hdf5" || die "No se pudo entrar en $HOME/hdf5"

mkdir -p build
cd build || die "No se pudo entrar en $HOME/hdf5/build"
rm -rf ./*

export CC="${CC:-clang}"
export CXX="${CXX:-clang++}"
export FC="${FC:-gfortran}"

export COMMON_CPPFLAGS="-I$FAKE_USR/include -I$TMX_PREFIX/include"
export COMMON_CFLAGS="-fPIC -fPIE -Oz -ffile-prefix-map=$DESTDIR="
export COMMON_CXXFLAGS="-fPIC -fPIE -Oz -ffile-prefix-map=$DESTDIR="
export COMMON_FCFLAGS="-fPIC -fPIE -Oz -ffile-prefix-map=$DESTDIR="

export BASE_LDFLAGS="-Wl,-z,max-page-size=16384 -Wl,-z,common-page-size=16384 -L$FAKE_USR/lib -L$TMX_PREFIX/lib"
export EXE_LDFLAGS="-pie $BASE_LDFLAGS"
export SHARED_LDFLAGS="$BASE_LDFLAGS"

export PKG_CONFIG_PATH="$FAKE_USR/lib/pkgconfig:$TMX_PREFIX/lib/pkgconfig:${PKG_CONFIG_PATH:-}"

log "Configurando HDF5 para Termux/Android"
cmake .. \
  -G "Unix Makefiles" \
  -DCMAKE_INSTALL_PREFIX="$APP_PREFIX" \
  -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_CROSSCOMPILING=OFF \
  -DCMAKE_C_COMPILER="$CC" \
  -DCMAKE_CXX_COMPILER="$CXX" \
  -DCMAKE_Fortran_COMPILER="$FC" \
  -DCMAKE_C_FLAGS="$COMMON_CFLAGS $COMMON_CPPFLAGS" \
  -DCMAKE_CXX_FLAGS="$COMMON_CXXFLAGS $COMMON_CPPFLAGS" \
  -DCMAKE_Fortran_FLAGS="$COMMON_FCFLAGS $COMMON_CPPFLAGS" \
  -DCMAKE_EXE_LINKER_FLAGS="$EXE_LDFLAGS" \
  -DCMAKE_SHARED_LINKER_FLAGS="$SHARED_LDFLAGS" \
  -DCMAKE_PREFIX_PATH="$FAKE_USR;$TMX_PREFIX" \
  -DCMAKE_FIND_ROOT_PATH="$TMX_PREFIX;$FAKE_USR" \
  -DBUILD_SHARED_LIBS=ON \
  -DBUILD_TESTING=OFF \
  -DHDF5_BUILD_EXAMPLES=OFF \
  -DHDF5_BUILD_TOOLS=ON \
  -DHDF5_BUILD_UTILS=ON \
  -DHDF5_BUILD_CPP_LIB=ON \
  -DHDF5_BUILD_FORTRAN=ON \
  -DHDF5_BUILD_JAVA=OFF \
  -DHDF5_BUILD_HL_LIB=ON \
  -DHDF5_ENABLE_PARALLEL=OFF \
  -DHDF5_ENABLE_Z_LIB_SUPPORT=ON \
  -DZLIB_INCLUDE_DIR="$TMX_PREFIX/include" \
  -DZLIB_LIBRARY_RELEASE="$TMX_PREFIX/lib/libz.so" \
  -DZLIB_LIBRARY="$TMX_PREFIX/lib/libz.so" \
  -DHDF5_ENABLE_SZIP_SUPPORT=ON \
  -DSZIP_INCLUDE_DIR="$FAKE_USR/include" \
  -DSZIP_LIBRARY_RELEASE="$FAKE_USR/lib/libsz.so" \
  -DSZIP_LIBRARY="$FAKE_USR/lib/libsz.so"

log "Compilando HDF5 con $JOBS nucleos"
cmake --build . --parallel "$JOBS"

log "Instalando HDF5 en fake_root"
DESTDIR="$DESTDIR" cmake --install .

log "Verificando la instalacion"
need_file "$FAKE_USR/lib/libhdf5.so"
need_file "$FAKE_USR/lib/libhdf5_hl.so"
need_file "$FAKE_USR/include/hdf5.h"
for lib in libhdf5.so libhdf5_hl.so libhdf5_fortran.so libhdf5_hl_fortran.so; do
  check_elf_16k "$FAKE_USR/lib/$lib"
done

grep -n '^#define H5_VERS_' "$FAKE_USR/include/H5public.h" | sed -n '1,6p'

log "Dependencias de libhdf5.so"
readelf -d "$FAKE_USR/lib/libhdf5.so" | grep NEEDED || true

log "Comprobando compresion zlib y SZIP"
readelf -d "$FAKE_USR/lib/libhdf5.so" | grep -i 'libz' || die "libhdf5.so no enlaza libz."
readelf -d "$FAKE_USR/lib/libhdf5.so" | grep -Ei 'libsz|libaec' || die "libhdf5.so no enlaza libsz/libaec."

log "HDF5 ${HDF5_VERSION} instalado y verificado en $FAKE_USR"
