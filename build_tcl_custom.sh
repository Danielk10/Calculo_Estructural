#!/data/data/com.termux/files/usr/bin/bash
set -euo pipefail

# ---------- Configuracion autocontenida ----------
# Tcl 8.6.18 para fake_root, con libreria compartida, binarios y headers.
export APP_PREFIX="${APP_PREFIX:-/data/data/com.diamon.civil/files/usr}"
export DESTDIR="${DESTDIR:-${DEST_DIR:-$HOME/fake_root}}"
export FAKE_USR="${FAKE_USR:-$DESTDIR$APP_PREFIX}"
export TMX_PREFIX="${TMX_PREFIX:-/data/data/com.termux/files/usr}"
JOBS="${JOBS:-$(nproc)}"

TCL_VERSION="${TCL_VERSION:-8.6.18}"
TCL_TAG="${TCL_TAG:-core-8-6-18}"
TCL_COMMIT="${TCL_COMMIT:-515167c897a7c8066abfbd71e8fe7bd8bf3569de}"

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
need_cmd git make clang pkg-config readelf nproc
mkdir -p "$FAKE_USR/lib" "$FAKE_USR/bin" "$FAKE_USR/include"

log "Descargando Tcl ${TCL_VERSION}"
rm -rf "$HOME/tcl"
git clone --branch "$TCL_TAG" --depth 1 https://github.com/tcltk/tcl.git "$HOME/tcl"
verify_git_commit "$HOME/tcl" "$TCL_COMMIT"
cd "$HOME/tcl/unix" || die "No se pudo entrar en $HOME/tcl/unix"

log "Limpiando build previo"
make clean 2>/dev/null || true

export CC="${CC:-clang}"
export CPPFLAGS="-I$FAKE_USR/include -I$TMX_PREFIX/include"
export CFLAGS="-fPIC -fPIE -Oz -ffile-prefix-map=$DESTDIR="
export LDFLAGS="-pie -Wl,-z,max-page-size=16384 -Wl,-z,common-page-size=16384 -L$FAKE_USR/lib -L$TMX_PREFIX/lib"
export PKG_CONFIG_PATH="$FAKE_USR/lib/pkgconfig:$TMX_PREFIX/lib/pkgconfig:${PKG_CONFIG_PATH:-}"

log "Configurando Tcl"
./configure \
  --prefix="$APP_PREFIX" \
  --enable-shared \
  --disable-symbols \
  CC="$CC" \
  CPPFLAGS="$CPPFLAGS" \
  CFLAGS="$CFLAGS" \
  LDFLAGS="$LDFLAGS"

log "Compilando Tcl con $JOBS nucleos"
make -j"$JOBS"

log "Instalando binarios y librerias sin docs"
make install-binaries DESTDIR="$DESTDIR"
make install-libraries DESTDIR="$DESTDIR"
make install-private-headers DESTDIR="$DESTDIR"

log "Ajustando tclConfig.sh"
if [ -f "$FAKE_USR/lib/tclConfig.sh" ]; then
  sed -i "s|$HOME/tcl/unix|$APP_PREFIX/lib|g" "$FAKE_USR/lib/tclConfig.sh"
  sed -i "s|$HOME/tcl|$APP_PREFIX/include|g" "$FAKE_USR/lib/tclConfig.sh"
  sed -i "s|$DESTDIR||g" "$FAKE_USR/lib/tclConfig.sh"
fi

if [ -f "$FAKE_USR/bin/tclsh8.6" ] && [ ! -e "$FAKE_USR/bin/tclsh" ]; then
  ln -sf tclsh8.6 "$FAKE_USR/bin/tclsh"
fi

log "Verificando init.tcl"
INIT_TCL="$(find "$FAKE_USR/lib" -maxdepth 2 -name 'init.tcl' 2>/dev/null | head -n1)"
if [ -z "$INIT_TCL" ]; then
  die "No se encontro init.tcl en $FAKE_USR/lib."
fi

log "Verificando la instalacion"
need_file "$FAKE_USR/lib/libtcl8.6.so"
need_file "$FAKE_USR/lib/tclConfig.sh"
need_file "$FAKE_USR/include/tcl.h"
check_elf_16k "$FAKE_USR/lib/libtcl8.6.so"
check_elf_16k "$FAKE_USR/bin/tclsh8.6"

ls -lh "$FAKE_USR/lib/libtcl8.6.so" "$FAKE_USR/lib/tclConfig.sh"
"$FAKE_USR/bin/tclsh8.6" <<'EOF'
puts "Tcl [info patchlevel] OK"
EOF

log "Tcl ${TCL_VERSION} instalado y verificado en $FAKE_USR"
