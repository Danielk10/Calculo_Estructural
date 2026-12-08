#!/data/data/com.termux/files/usr/bin/bash
set -euo pipefail

# ---------- Configuracion autocontenida ----------
# SPOOLES 2.2 con las correcciones oficiales de CalculiX 2.24.
# Solo instala librerias estaticas y cabeceras; no toca el ejecutable ccx.
export APP_PREFIX="${APP_PREFIX:-/data/data/com.diamon.civil/files/usr}"
export DESTDIR="${DESTDIR:-${DEST_DIR:-$HOME/fake_root}}"
export FAKE_USR="${FAKE_USR:-$DESTDIR$APP_PREFIX}"
export TMX_PREFIX="${TMX_PREFIX:-/data/data/com.termux/files/usr}"
JOBS="${JOBS:-$(nproc)}"

CALCULIX_VERSION="${CALCULIX_VERSION:-2.24}"
SPOOLES_URL="https://www.netlib.org/linalg/spooles/spooles.2.2.tgz"
SPOOLES_SHA256="${SPOOLES_SHA256:-a84559a0e987a1e423055ef4fdf3035d55b65bbe4bf915efaa1a35bef7f8c5dd}"
CORRECTION_TAR="ccx_${CALCULIX_VERSION}.SPOOLEScorrection.tar.bz2"
CORRECTION_URL="https://www.dhondt.de/${CORRECTION_TAR}"
CORRECTION_SHA256="${CORRECTION_SHA256:-be2ab25972ae95264ff6ab7fd16d7122179cfb867dc373f41bb1d63b98688b00}"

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

cd "$HOME" || die "No se pudo entrar en $HOME."

# No se ejecuta "pkg update" ni se instala nada automaticamente.
need_cmd wget tar make clang clang++ gfortran ar readelf sha256sum nproc

mkdir -p "$FAKE_USR/include" "$FAKE_USR/lib"

export CC="${CC:-clang}"
export CXX="${CXX:-clang++}"
export FC="${FC:-gfortran}"

export COMMON_CFLAGS="-fPIC -fPIE -Oz -ffile-prefix-map=$DESTDIR= -Wno-int-conversion -Wno-incompatible-pointer-types -Wno-implicit-function-declaration -I$FAKE_USR/include -I$TMX_PREFIX/include"
export COMMON_LDFLAGS="-pie -Wl,-z,max-page-size=16384 -Wl,-z,common-page-size=16384 -L$FAKE_USR/lib -L$TMX_PREFIX/lib"
export PKG_CONFIG_PATH="$FAKE_USR/lib/pkgconfig:$TMX_PREFIX/lib/pkgconfig:${PKG_CONFIG_PATH:-}"
export LD_LIBRARY_PATH="$FAKE_USR/lib:$TMX_PREFIX/lib:${LD_LIBRARY_PATH:-}"

log "Descargando SPOOLES 2.2"
rm -rf "$HOME/SPOOLES.2.2"
mkdir -p "$HOME/SPOOLES.2.2"
cd "$HOME/SPOOLES.2.2" || die "No se pudo entrar en $HOME/SPOOLES.2.2"
wget -O spooles.2.2.tgz "$SPOOLES_URL"
echo "$SPOOLES_SHA256  spooles.2.2.tgz" | sha256sum -c -
tar -xzf spooles.2.2.tgz
rm -f spooles.2.2.tgz
[ -f Make.inc ] || die "SPOOLES no se extrajo correctamente: falta Make.inc."

log "Aplicando correccion oficial de CalculiX $CALCULIX_VERSION"
wget -O "$CORRECTION_TAR" "$CORRECTION_URL"
echo "$CORRECTION_SHA256  $CORRECTION_TAR" | sha256sum -c -
# El archivo contiene ./CalculiX/ccx_X.XX/SPOOLES.2.2/...: se eliminan esas
# cuatro componentes para sobrescribir los archivos en $HOME/SPOOLES.2.2.
tar -xjf "$CORRECTION_TAR" -C "$HOME/SPOOLES.2.2" --strip-components=4
rm -f "$CORRECTION_TAR"
[ -f I2Ohash/src/util.c ] || die "La correccion de SPOOLES no se aplico correctamente."

log "Aplicando correcciones manuales segun CalculiX README"
sed -i 's/drawTree.c/draw.c/g' Tree/src/makeGlobalLib
sed -i 's|# cd misc/src|cd misc/src|g' makefile

log "Configurando Make.inc para Termux/Android"
sed -i "s|^ *CC =.*|  CC = $CC|g" Make.inc
# Se escapa el signo $ para que sed inserte literalmente $(OPTLEVEL).
sed -i "s|^ *CFLAGS =.*|  CFLAGS = \$(OPTLEVEL) $COMMON_CFLAGS|g" Make.inc
sed -i "s|^ *OPTLEVEL =.*|  OPTLEVEL = -Oz|g" Make.inc
if grep -q "^ *LDFLAGS =" Make.inc; then
  sed -i "s|^ *LDFLAGS =.*|  LDFLAGS = $COMMON_LDFLAGS|g" Make.inc
else
  echo "  LDFLAGS = $COMMON_LDFLAGS" >> Make.inc
fi

log "Compilando SPOOLES (libreria base) con $JOBS nucleos"
make lib -j"$JOBS"

log "Compilando SPOOLES Multi-Thread (MT) con $JOBS nucleos"
cd MT/src || die "No se pudo entrar en MT/src"
make -j"$JOBS"
cd "$HOME/SPOOLES.2.2" || die "No se pudo volver a $HOME/SPOOLES.2.2"

log "Instalando SPOOLES en fake_root"
mkdir -p "$FAKE_USR/include/spooles"
find . -name '*.h' -print0 | tar --null -cf - -T - \
  | (cd "$FAKE_USR/include/spooles" && tar -xf -)

need_file spooles.a
need_file MT/src/spoolesMT.a
cp spooles.a "$FAKE_USR/lib/libspooles.a"
cp MT/src/spoolesMT.a "$FAKE_USR/lib/libspoolesMT.a"

need_file "$FAKE_USR/lib/libspooles.a"
need_file "$FAKE_USR/lib/libspoolesMT.a"
[ -s "$FAKE_USR/lib/libspooles.a" ] || die "libspooles.a esta vacia."
[ -s "$FAKE_USR/lib/libspoolesMT.a" ] || die "libspoolesMT.a esta vacia."

log "Verificando contenido de las librerias"
ar t "$FAKE_USR/lib/libspooles.a" | sed -n '1,5p'
ar t "$FAKE_USR/lib/libspoolesMT.a" | sed -n '1,5p'

log "SPOOLES 2.2 instalado en $FAKE_USR/lib"
