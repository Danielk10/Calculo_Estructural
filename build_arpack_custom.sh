#!/data/data/com.termux/files/usr/bin/bash
set -euo pipefail

# ---------- Configuracion autocontenida ----------
# ARPACK-NG 3.9.1 estatico, enlazado contra OpenBLAS de fake_root.
export APP_PREFIX="${APP_PREFIX:-/data/data/com.diamon.civil/files/usr}"
export DESTDIR="${DESTDIR:-${DEST_DIR:-$HOME/fake_root}}"
export FAKE_USR="${FAKE_USR:-$DESTDIR$APP_PREFIX}"
export TMX_PREFIX="${TMX_PREFIX:-/data/data/com.termux/files/usr}"
JOBS="${JOBS:-$(nproc)}"

ARPACK_VERSION="${ARPACK_VERSION:-3.9.1}"
ARPACK_COMMIT="${ARPACK_COMMIT:-40329031ae8deb7c1e26baf8353fa384fc37c251}"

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
need_cmd git cmake make clang gfortran readelf nproc
need_file "$FAKE_USR/lib/libopenblas.so"
mkdir -p "$FAKE_USR/include" "$FAKE_USR/lib"

export CC="${CC:-clang}"
export FC="${FC:-gfortran}"
export COMMON_CFLAGS="-fPIC -fPIE -Oz -ffile-prefix-map=$DESTDIR= -I$FAKE_USR/include -I$TMX_PREFIX/include"
export COMMON_FFLAGS="-fPIC -fPIE -Oz -fallow-argument-mismatch -Wno-error"
export LDFLAGS="-pie -Wl,-z,max-page-size=16384 -Wl,-z,common-page-size=16384 -L$FAKE_USR/lib -L$TMX_PREFIX/lib"

log "Descargando ARPACK-NG ${ARPACK_VERSION}"
rm -rf "$HOME/arpack-ng"
git clone --branch "$ARPACK_VERSION" --depth 1 \
  https://github.com/opencollab/arpack-ng.git "$HOME/arpack-ng"
verify_git_commit "$HOME/arpack-ng" "$ARPACK_COMMIT"
cd "$HOME/arpack-ng" || die "No se pudo entrar en $HOME/arpack-ng"

mkdir -p build
cd build || die "No se pudo entrar en $HOME/arpack-ng/build"
rm -rf ./*

log "Configurando ARPACK-NG"
cmake .. \
  -DCMAKE_INSTALL_PREFIX="$APP_PREFIX" \
  -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_C_COMPILER="$CC" \
  -DCMAKE_Fortran_COMPILER="$FC" \
  -DCMAKE_C_FLAGS="$COMMON_CFLAGS" \
  -DCMAKE_Fortran_FLAGS="$COMMON_FFLAGS" \
  -DCMAKE_EXE_LINKER_FLAGS="$LDFLAGS" \
  -DBLAS_LIBRARIES="$FAKE_USR/lib/libopenblas.so" \
  -DLAPACK_LIBRARIES="$FAKE_USR/lib/libopenblas.so" \
  -DBUILD_SHARED_LIBS=OFF \
  -DEXAMPLES=OFF \
  -DTESTS=OFF

log "Compilando ARPACK-NG con $JOBS nucleos"
cmake --build . --parallel "$JOBS"

log "Instalando ARPACK-NG en fake_root"
DESTDIR="$DESTDIR" cmake --install .

log "Verificando la instalacion"
need_file "$FAKE_USR/lib/libarpack.a"
[ -s "$FAKE_USR/lib/libarpack.a" ] || die "libarpack.a esta vacia."
ar t "$FAKE_USR/lib/libarpack.a" | sed -n '1,5p'

find "$FAKE_USR/include" -maxdepth 1 -iname '*arpack*' -print | sort || true

log "ARPACK-NG ${ARPACK_VERSION} instalado y verificado en $FAKE_USR"
