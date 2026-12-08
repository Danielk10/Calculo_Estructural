#!/data/data/com.termux/files/usr/bin/bash
set -euo pipefail

# ---------- Configuracion autocontenida ----------
# Tk 8.6.18 para fake_root. Requiere Tcl 8.6.18 y las librerias X11 de Termux.
export APP_PREFIX="${APP_PREFIX:-/data/data/com.diamon.civil/files/usr}"
export DESTDIR="${DESTDIR:-${DEST_DIR:-$HOME/fake_root}}"
export FAKE_USR="${FAKE_USR:-$DESTDIR$APP_PREFIX}"
export TMX_PREFIX="${TMX_PREFIX:-/data/data/com.termux/files/usr}"
JOBS="${JOBS:-$(nproc)}"

TK_VERSION="${TK_VERSION:-8.6.18}"
TK_TAG="${TK_TAG:-core-8-6-18}"
TK_COMMIT="${TK_COMMIT:-6dbe68819aac4a22f6f7a143133ce26c5e8d2b05}"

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

# No se ejecuta "pkg update" ni "pkg install". X11 debe estar instalado.
need_cmd git make clang pkg-config readelf nproc
need_file "$FAKE_USR/lib/libtcl8.6.so"
need_file "$FAKE_USR/include/tcl.h"
need_file "$FAKE_USR/lib/tclConfig.sh"
need_file "$TMX_PREFIX/include/X11/X.h"
need_file "$TMX_PREFIX/include/X11/Xlib.h"
need_file "$TMX_PREFIX/include/X11/Xft/Xft.h"
need_file "$TMX_PREFIX/lib/libX11.so"
need_file "$TMX_PREFIX/lib/libXft.so"
need_file "$TMX_PREFIX/lib/libXext.so"

mkdir -p "$FAKE_USR/include" "$FAKE_USR/lib"

log "Descargando Tk ${TK_VERSION}"
rm -rf "$HOME/tk"
git clone --branch "$TK_TAG" --depth 1 https://github.com/tcltk/tk.git "$HOME/tk"
verify_git_commit "$HOME/tk" "$TK_COMMIT"
cd "$HOME/tk/unix" || die "No se pudo entrar en $HOME/tk/unix"
make clean 2>/dev/null || true

export CC="${CC:-clang}"
export CPPFLAGS="-I$FAKE_USR/include -I$TMX_PREFIX/include -I$TMX_PREFIX/include/X11"
export CFLAGS="-fPIC -fPIE -Oz -ffile-prefix-map=$DESTDIR="
export LDFLAGS="-pie -Wl,-z,max-page-size=16384 -Wl,-z,common-page-size=16384 -L$FAKE_USR/lib -L$TMX_PREFIX/lib"
export PKG_CONFIG_PATH="$FAKE_USR/lib/pkgconfig:$TMX_PREFIX/lib/pkgconfig:${PKG_CONFIG_PATH:-}"
export LD_LIBRARY_PATH="$FAKE_USR/lib:$TMX_PREFIX/lib:${LD_LIBRARY_PATH:-}"

log "Configurando Tk con X11"
./configure \
  --prefix="$APP_PREFIX" \
  --enable-shared \
  --enable-threads \
  --disable-symbols \
  --with-tcl="$FAKE_USR/lib" \
  CC="$CC" \
  CPPFLAGS="$CPPFLAGS" \
  CFLAGS="$CFLAGS" \
  LDFLAGS="$LDFLAGS"

log "Compilando Tk con $JOBS nucleos"
make binaries libraries -j"$JOBS"

log "Instalando Tk"
make install-binaries DESTDIR="$DESTDIR"
make install-libraries DESTDIR="$DESTDIR"
make install-private-headers DESTDIR="$DESTDIR"

log "Ajustando tkConfig.sh"
if [ -f "$FAKE_USR/lib/tkConfig.sh" ]; then
  sed -i "s|$HOME/tk/unix|$APP_PREFIX/lib|g" "$FAKE_USR/lib/tkConfig.sh"
  sed -i "s|$HOME/tk|$APP_PREFIX/include|g" "$FAKE_USR/lib/tkConfig.sh"
  sed -i "s|$DESTDIR||g" "$FAKE_USR/lib/tkConfig.sh"
fi

if [ -f "$FAKE_USR/bin/wish8.6" ] && [ ! -e "$FAKE_USR/bin/wish" ]; then
  ln -sf wish8.6 "$FAKE_USR/bin/wish"
fi

log "Verificando la instalacion"
need_file "$FAKE_USR/lib/libtk8.6.so"
need_file "$FAKE_USR/lib/tkConfig.sh"
need_file "$FAKE_USR/include/tk.h"
need_file "$FAKE_USR/include/tkDecls.h"
need_file "$FAKE_USR/lib/tk8.6/tk.tcl"
check_elf_16k "$FAKE_USR/lib/libtk8.6.so"
check_elf_16k "$FAKE_USR/bin/wish8.6"

ls -lh "$FAKE_USR/lib/libtk8.6.so" "$FAKE_USR/lib/tkConfig.sh"
ls -lh "$FAKE_USR/bin"/wish*

log "Tk ${TK_VERSION} instalado y verificado en $FAKE_USR"
