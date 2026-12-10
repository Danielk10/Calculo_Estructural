#!/data/data/com.termux/files/usr/bin/bash
set -euo pipefail

# ---------- Configuracion autocontenida ----------
# OpenBLAS 0.3.34 (LP64) con LAPACK, sin tests, para fake_root.
export APP_PREFIX="${APP_PREFIX:-/data/data/com.diamon.civil/files/usr}"
export DESTDIR="${DESTDIR:-${DEST_DIR:-$HOME/fake_root}}"
export FAKE_USR="${FAKE_USR:-$DESTDIR$APP_PREFIX}"
export TMX_PREFIX="${TMX_PREFIX:-/data/data/com.termux/files/usr}"
JOBS="${JOBS:-$(nproc)}"

OPENBLAS_VERSION="${OPENBLAS_VERSION:-0.3.34}"
OPENBLAS_COMMIT="${OPENBLAS_COMMIT:-e0166008be8e466242aa76b2ff75ce3f0fbf574a}"
OPENBLAS_MAX_THREADS="${OPENBLAS_MAX_THREADS:-$(nproc)}"
# Nunca compilar por debajo de 8 hilos: la APK puede ejecutarse en telefonos
# de 8 nucleos aunque el equipo que compila tenga menos. OpenBLAS ajusta el
# numero real de hilos a los nucleos disponibles en tiempo de ejecucion.
if [ "$OPENBLAS_MAX_THREADS" -lt 8 ]; then
  OPENBLAS_MAX_THREADS=8
fi
SRC="$HOME/OpenBLAS-${OPENBLAS_VERSION}"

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

# Solo se limpia OpenBLAS; nunca todo fake_root.
need_cmd git make clang gfortran llvm-ar llvm-ranlib ld.lld readelf nproc
rm -rf "$SRC" "$HOME/OpenBLAS"
mkdir -p "$FAKE_USR/include" "$FAKE_USR/lib"

log "Descargando OpenBLAS ${OPENBLAS_VERSION}"
git clone --branch "v${OPENBLAS_VERSION}" --depth 1 \
  https://github.com/OpenMathLib/OpenBLAS.git "$SRC"
verify_git_commit "$SRC" "$OPENBLAS_COMMIT"
cd "$SRC" || die "No se pudo entrar en $SRC"

export CC="${CC:-clang}"
export HOSTCC="${HOSTCC:-clang}"
export FC="${FC:-gfortran}"
export AR="${AR:-llvm-ar}"
export RANLIB="${RANLIB:-llvm-ranlib}"
export LD="${LD:-ld.lld}"

export CFLAGS="-fPIC -Oz -ffile-prefix-map=$DESTDIR="
export FFLAGS="-fPIC -Oz"
export LDFLAGS="-Wl,-z,max-page-size=16384 -Wl,-z,common-page-size=16384"

log "Compilando OpenBLAS con LAPACK (sin tests) con $JOBS nucleos"
make \
  TARGET=ARMV8 \
  BINARY=64 \
  ONLYCBLAS=0 \
  NOFORTRAN=0 \
  DYNAMIC_ARCH=1 \
  USE_THREAD=1 \
  NUM_THREADS="$OPENBLAS_MAX_THREADS" \
  CROSS=1 \
  CC="$CC" \
  HOSTCC="$HOSTCC" \
  FC="$FC" \
  CFLAGS="$CFLAGS" \
  FFLAGS="$FFLAGS" \
  LDFLAGS="$LDFLAGS" \
  AR="$AR" \
  RANLIB="$RANLIB" \
  LD="$LD" \
  -j"$JOBS"

log "Instalando OpenBLAS en fake_root"
# OpenBLAS concatena DESTDIR automaticamente a PREFIX.
make \
  PREFIX="$APP_PREFIX" \
  TARGET=ARMV8 \
  BINARY=64 \
  ONLYCBLAS=0 \
  NOFORTRAN=0 \
  DYNAMIC_ARCH=1 \
  USE_THREAD=1 \
  NUM_THREADS="$OPENBLAS_MAX_THREADS" \
  CROSS=1 \
  CC="$CC" \
  HOSTCC="$HOSTCC" \
  FC="$FC" \
  CFLAGS="$CFLAGS" \
  FFLAGS="$FFLAGS" \
  LDFLAGS="$LDFLAGS" \
  AR="$AR" \
  RANLIB="$RANLIB" \
  LD="$LD" \
  install

log "Verificando la instalacion"
need_file "$FAKE_USR/lib/libopenblas.so"
need_file "$FAKE_USR/include/cblas.h"
need_file "$FAKE_USR/include/lapacke.h"
check_elf_16k "$FAKE_USR/lib/libopenblas.so"

readelf -d "$FAKE_USR/lib/libopenblas.so" | grep NEEDED || true
grep -n '^#define OPENBLAS_VERSION' "$FAKE_USR/include/openblas_config.h" || true

log "OpenBLAS ${OPENBLAS_VERSION} instalado en $FAKE_USR"
