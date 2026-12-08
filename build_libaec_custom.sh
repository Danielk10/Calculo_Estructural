#!/data/data/com.termux/files/usr/bin/bash
set -euo pipefail

# ---------- Configuracion autocontenida ----------
# libaec 1.1.8 (SZIP) para fake_root. Requisito de HDF5 con SZIP.
export APP_PREFIX="${APP_PREFIX:-/data/data/com.diamon.civil/files/usr}"
export DESTDIR="${DESTDIR:-${DEST_DIR:-$HOME/fake_root}}"
export FAKE_USR="${FAKE_USR:-$DESTDIR$APP_PREFIX}"
export TMX_PREFIX="${TMX_PREFIX:-/data/data/com.termux/files/usr}"
JOBS="${JOBS:-$(nproc)}"

LIBAEC_VERSION="${LIBAEC_VERSION:-1.1.8}"
LIBAEC_TAG="${LIBAEC_TAG:-v1.1.8}"
LIBAEC_COMMIT="${LIBAEC_COMMIT:-f495d5328a6bc17f93356c4784ef0065f3c4806e}"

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
need_cmd git cmake make clang clang++ readelf nproc
mkdir -p "$FAKE_USR/lib" "$FAKE_USR/include"

export CC="${CC:-clang}"
export CXX="${CXX:-clang++}"

export COMMON_CPPFLAGS="-I$FAKE_USR/include -I$TMX_PREFIX/include"
export COMMON_CFLAGS="-fPIC -fPIE -Oz -ffile-prefix-map=$DESTDIR="
export COMMON_CXXFLAGS="-fPIC -fPIE -Oz -ffile-prefix-map=$DESTDIR="
export BASE_LDFLAGS="-Wl,-z,max-page-size=16384 -Wl,-z,common-page-size=16384 -L$FAKE_USR/lib -L$TMX_PREFIX/lib"
export EXE_LDFLAGS="-pie $BASE_LDFLAGS"
export SHARED_LDFLAGS="$BASE_LDFLAGS"
export PKG_CONFIG_PATH="$FAKE_USR/lib/pkgconfig:$TMX_PREFIX/lib/pkgconfig:${PKG_CONFIG_PATH:-}"

log "Descargando libaec ${LIBAEC_VERSION}"
rm -rf "$HOME/libaec"
git clone --branch "$LIBAEC_TAG" --depth 1 \
  https://github.com/Deutsches-Klimarechenzentrum/libaec.git "$HOME/libaec"
verify_git_commit "$HOME/libaec" "$LIBAEC_COMMIT"
cd "$HOME/libaec" || die "No se pudo entrar en $HOME/libaec"

mkdir -p build
cd build || die "No se pudo entrar en $HOME/libaec/build"
rm -rf ./*

log "Configurando libaec"
cmake .. \
  -G "Unix Makefiles" \
  -DCMAKE_INSTALL_PREFIX="$APP_PREFIX" \
  -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_C_COMPILER="$CC" \
  -DCMAKE_CXX_COMPILER="$CXX" \
  -DCMAKE_C_FLAGS="$COMMON_CFLAGS $COMMON_CPPFLAGS" \
  -DCMAKE_CXX_FLAGS="$COMMON_CXXFLAGS $COMMON_CPPFLAGS" \
  -DCMAKE_EXE_LINKER_FLAGS="$EXE_LDFLAGS" \
  -DCMAKE_SHARED_LINKER_FLAGS="$SHARED_LDFLAGS" \
  -DBUILD_SHARED_LIBS=ON \
  -DBUILD_TESTING=OFF

log "Compilando libaec con $JOBS nucleos"
cmake --build . --parallel "$JOBS"

log "Instalando libaec en fake_root"
DESTDIR="$DESTDIR" cmake --install .

log "Verificando la instalacion"
need_file "$FAKE_USR/lib/libaec.so"
need_file "$FAKE_USR/lib/libsz.so"
check_elf_16k "$FAKE_USR/lib/libaec.so"
check_elf_16k "$FAKE_USR/lib/libsz.so"

find "$FAKE_USR/include" \( -name 'libaec.h' -o -name 'szlib.h' \) -print | sort

readelf -d "$FAKE_USR/lib/libsz.so" | grep NEEDED || true

log "libaec ${LIBAEC_VERSION} instalado y verificado en $FAKE_USR"
