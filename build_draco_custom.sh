#!/data/data/com.termux/files/usr/bin/bash
set -euo pipefail

# ---------- Configuracion autocontenida ----------
# Draco 1.5.9 para fake_root, con libreria compartida y headers.
export APP_PREFIX="${APP_PREFIX:-/data/data/com.diamon.civil/files/usr}"
export DESTDIR="${DESTDIR:-${DEST_DIR:-$HOME/fake_root}}"
export FAKE_USR="${FAKE_USR:-$DESTDIR$APP_PREFIX}"
export TMX_PREFIX="${TMX_PREFIX:-/data/data/com.termux/files/usr}"
JOBS="${JOBS:-$(nproc)}"

DRACO_VERSION="${DRACO_VERSION:-1.5.9}"
DRACO_COMMIT="${DRACO_COMMIT:-554628821c3448319d7d4ae48db170b8c63e1aaf}"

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
need_cmd git cmake make clang clang++ readelf find nproc
mkdir -p "$FAKE_USR/lib" "$FAKE_USR/include"

export CC="${CC:-clang}"
export CXX="${CXX:-clang++}"

log "Descargando Draco ${DRACO_VERSION}"
rm -rf "$HOME/draco"
git clone --branch "$DRACO_VERSION" --depth 1 \
  https://github.com/google/draco.git "$HOME/draco"
verify_git_commit "$HOME/draco" "$DRACO_COMMIT"
cd "$HOME/draco" || die "No se pudo entrar en $HOME/draco"

mkdir -p build
cd build || die "No se pudo entrar en $HOME/draco/build"
rm -rf ./*

log "Configurando Draco"
cmake .. \
  -DCMAKE_INSTALL_PREFIX="$APP_PREFIX" \
  -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_C_COMPILER="$CC" \
  -DCMAKE_CXX_COMPILER="$CXX" \
  -DCMAKE_C_FLAGS="-fPIC -fPIE -Oz -ffile-prefix-map=$DESTDIR=" \
  -DCMAKE_CXX_FLAGS="-fPIC -fPIE -Oz -ffile-prefix-map=$DESTDIR=" \
  -DCMAKE_EXE_LINKER_FLAGS="-pie -Wl,-z,max-page-size=16384 -Wl,-z,common-page-size=16384" \
  -DCMAKE_SHARED_LINKER_FLAGS="-Wl,-z,max-page-size=16384 -Wl,-z,common-page-size=16384" \
  -DDRACO_TESTS=OFF \
  -DBUILD_SHARED_LIBS=ON

log "Compilando Draco con $JOBS nucleos"
cmake --build . --parallel "$JOBS"

log "Instalando Draco en fake_root"
DESTDIR="$DESTDIR" cmake --install .

log "Verificando la instalacion"
need_file "$FAKE_USR/include/draco/compression/decode.h"
DRACO_SO="$(find "$FAKE_USR/lib" -maxdepth 1 -name 'libdraco.so*' -print -quit)"
[ -n "$DRACO_SO" ] || die "No se encontro libdraco.so tras la instalacion."
while IFS= read -r lib; do
  check_elf_16k "$lib"
done < <(find "$FAKE_USR/lib" -maxdepth 1 -name 'libdraco.so*' -type f -print)

find "$FAKE_USR/include/draco" -maxdepth 2 -name '*.h' | sort | sed -n '1,10p'

log "Draco ${DRACO_VERSION} instalado y verificado en $FAKE_USR"
