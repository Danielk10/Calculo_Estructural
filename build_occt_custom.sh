#!/data/data/com.termux/files/usr/bin/bash
set -euo pipefail

# ---------- Configuracion autocontenida ----------
# OpenCASCADE Technology 8.0.2 con Draw/Tcl/Tk, FreeType, FreeImage,
# RapidJSON, oneTBB y Draco. No instala paquetes del sistema.
export APP_PREFIX="${APP_PREFIX:-/data/data/com.diamon.civil/files/usr}"
export DESTDIR="${DESTDIR:-${DEST_DIR:-$HOME/fake_root}}"
export FAKE_USR="${FAKE_USR:-$DESTDIR$APP_PREFIX}"
export TMX_PREFIX="${TMX_PREFIX:-/data/data/com.termux/files/usr}"
JOBS="${JOBS:-$(nproc)}"

OCCT_VERSION="${OCCT_VERSION:-8.0.2}"
OCCT_TAG="${OCCT_TAG:-V8_0_2}"
OCCT_URL="https://github.com/Open-Cascade-SAS/OCCT/archive/refs/tags/${OCCT_TAG}.tar.gz"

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
    echo "# OCCT: $OCCT_VERSION"
    local v
    for v in APP_PREFIX DESTDIR FAKE_USR TMX_PREFIX JOBS CC CXX \
             FREETYPE_PREFIX FREEIMAGE_PREFIX CFLAGS CXXFLAGS CPPFLAGS \
             LDFLAGS PKG_CONFIG_PATH LD_LIBRARY_PATH PATH; do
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
need_cmd wget tar cmake make clang clang++ python3 readelf find nproc

export CC="${CC:-clang}"
export CXX="${CXX:-clang++}"

FREETYPE_PREFIX=""
FREEIMAGE_PREFIX=""

log "Verificando Tcl/Tk instalados en fake_root"
need_file "$FAKE_USR/lib/tclConfig.sh"
need_file "$FAKE_USR/lib/tkConfig.sh"
need_file "$FAKE_USR/lib/libtcl8.6.so"
need_file "$FAKE_USR/lib/libtk8.6.so"
need_file "$FAKE_USR/lib/tcl8.6/init.tcl"
need_file "$FAKE_USR/lib/tk8.6/tk.tcl"

log "Verificando FreeType"
if [ -f "$FAKE_USR/lib/libfreetype.so" ] && [ -f "$FAKE_USR/include/freetype2/ft2build.h" ]; then
  FREETYPE_PREFIX="$FAKE_USR"
  echo "FreeType encontrado en fake_root"
elif [ -f "$TMX_PREFIX/lib/libfreetype.so" ] && [ -f "$TMX_PREFIX/include/freetype2/ft2build.h" ]; then
  FREETYPE_PREFIX="$TMX_PREFIX"
  echo "FreeType encontrado en Termux prefix"
else
  die "FreeType no encontrado en fake_root ni en Termux prefix."
fi

log "Verificando FreeImage"
if [ -f "$FAKE_USR/lib/libfreeimage.so" ] || [ -f "$FAKE_USR/lib/libFreeImage.so" ]; then
  FREEIMAGE_PREFIX="$FAKE_USR"
  echo "FreeImage encontrado en fake_root"
elif [ -f "$TMX_PREFIX/lib/libfreeimage.so" ] || [ -f "$TMX_PREFIX/lib/libFreeImage.so" ]; then
  FREEIMAGE_PREFIX="$TMX_PREFIX"
  echo "FreeImage encontrado en Termux prefix"
else
  die "FreeImage no encontrado."
fi

log "Verificando RapidJSON, oneTBB y Draco"
need_file "$FAKE_USR/include/rapidjson/rapidjson.h"
need_file "$FAKE_USR/include/tbb/tbb.h"
need_file "$FAKE_USR/lib/libtbb.so"
need_file "$FAKE_USR/include/draco/compression/decode.h"
need_file "$FAKE_USR/lib/libdraco.so"

export COMMON_CFLAGS="-fPIC -fPIE -Oz -ffile-prefix-map=$DESTDIR= -I$FAKE_USR/include -I$FREETYPE_PREFIX/include/freetype2 -I$TMX_PREFIX/include"
export COMMON_CXXFLAGS="$COMMON_CFLAGS"
export CPPFLAGS="-I$FAKE_USR/include -I$FREETYPE_PREFIX/include/freetype2 -I$TMX_PREFIX/include"
export BASE_LDFLAGS="-Wl,-z,max-page-size=16384 -Wl,-z,common-page-size=16384 -L$FAKE_USR/lib -L$TMX_PREFIX/lib -L$FREETYPE_PREFIX/lib -L$FREEIMAGE_PREFIX/lib"
export EXE_LDFLAGS="-pie $BASE_LDFLAGS"
export SHARED_LDFLAGS="$BASE_LDFLAGS"
export PKG_CONFIG_PATH="$FAKE_USR/lib/pkgconfig:$TMX_PREFIX/lib/pkgconfig:${PKG_CONFIG_PATH:-}"
export LD_LIBRARY_PATH="$FAKE_USR/lib:$TMX_PREFIX/lib:$FREETYPE_PREFIX/lib:$FREEIMAGE_PREFIX/lib:${LD_LIBRARY_PATH:-}"

log "Descargando OpenCASCADE ${OCCT_VERSION}"
rm -rf "$HOME/occt"
rm -rf "$HOME"/OCCT-*
wget -O "$HOME/occt.tar.gz" "$OCCT_URL"
tar -xzf "$HOME/occt.tar.gz" -C "$HOME"
rm -f "$HOME/occt.tar.gz"
OCCT_DIR="$(find "$HOME" -maxdepth 1 -type d -name 'OCCT-*' | head -n1)"
[ -n "$OCCT_DIR" ] || die "No se encontro el directorio OCCT-* tras extraer el archivo."
mv "$OCCT_DIR" "$HOME/occt"
cd "$HOME/occt" || die "No se pudo entrar en $HOME/occt"

log "Buscando y parcheando bloqueo de Draw en Android"
grep -Rni "Draw module is turned off due to it is not supported on Android" . || true

need_file "CMakeLists.txt"
cp CMakeLists.txt CMakeLists.txt.bak

python3 - <<'PY'
from pathlib import Path
p = Path("CMakeLists.txt")
s = p.read_text()

s = s.replace(
    'message (STATUS "Info. Draw module is turned off due to it is not supported on Android")',
    'message (STATUS "Info. Draw module is forced ON on Android by local patch")'
)
s = s.replace(
    'set (BUILD_MODULE_Draw OFF CACHE BOOL "${BUILD_MODULE_Draw_DESCR}" FORCE)',
    '# patched out: keep BUILD_MODULE_Draw ON on Android'
)
p.write_text(s)
PY

grep -n "Draw module is forced ON on Android by local patch" CMakeLists.txt \
  || die "No se aplico el parche de Draw en CMakeLists.txt."
if grep -n 'set (BUILD_MODULE_Draw OFF CACHE BOOL "${BUILD_MODULE_Draw_DESCR}" FORCE)' CMakeLists.txt; then
  die "Sigue presente la linea que fuerza BUILD_MODULE_Draw=OFF."
fi

mkdir -p build
cd build || die "No se pudo entrar en $HOME/occt/build"
rm -rf ./*

log "Configurando OpenCASCADE ${OCCT_VERSION} con Draw/Tcl/Tk + FreeType + FreeImage"
cmake .. \
  -DCMAKE_INSTALL_PREFIX="$APP_PREFIX" \
  -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_C_COMPILER="$CC" \
  -DCMAKE_CXX_COMPILER="$CXX" \
  -DCMAKE_C_FLAGS="$COMMON_CFLAGS" \
  -DCMAKE_CXX_FLAGS="$COMMON_CXXFLAGS" \
  -DCMAKE_SHARED_LINKER_FLAGS="$SHARED_LDFLAGS" \
  -DCMAKE_MODULE_LINKER_FLAGS="$SHARED_LDFLAGS" \
  -DCMAKE_EXE_LINKER_FLAGS="$EXE_LDFLAGS" \
  -DCMAKE_PREFIX_PATH="$FAKE_USR;$TMX_PREFIX" \
  -DBUILD_LIBRARY_TYPE=Shared \
  -DBUILD_MODULE_Draw=ON \
  -DUSE_FREETYPE=ON \
  -DUSE_FREEIMAGE=ON \
  -DUSE_RAPIDJSON=ON \
  -DUSE_TBB=ON \
  -DUSE_DRACO=ON \
  -DUSE_VTK=OFF \
  -DUSE_GLX=OFF \
  -DUSE_OPENGL=OFF \
  -DUSE_GLES2=ON \
  -DBUILD_DOC_Overview=OFF \
  -DBUILD_SAMPLES_QT=OFF \
  -DBUILD_SAMPLES_MFC=OFF \
  -D3RDPARTY_DIR="$FAKE_USR" \
  -D3RDPARTY_TCL_DIR="$FAKE_USR" \
  -D3RDPARTY_TCL_INCLUDE_DIR="$FAKE_USR/include" \
  -D3RDPARTY_TCL_LIBRARY_DIR="$FAKE_USR/lib" \
  -D3RDPARTY_TK_DIR="$FAKE_USR" \
  -D3RDPARTY_TK_INCLUDE_DIR="$FAKE_USR/include" \
  -D3RDPARTY_TK_LIBRARY_DIR="$FAKE_USR/lib" \
  -D3RDPARTY_FREETYPE_DIR="$FREETYPE_PREFIX" \
  -D3RDPARTY_FREETYPE_INCLUDE_DIR="$FREETYPE_PREFIX/include/freetype2" \
  -D3RDPARTY_FREETYPE_LIBRARY_DIR="$FREETYPE_PREFIX/lib" \
  -D3RDPARTY_FREEIMAGE_DIR="$FREEIMAGE_PREFIX" \
  -D3RDPARTY_FREEIMAGE_INCLUDE_DIR="$FREEIMAGE_PREFIX/include" \
  -D3RDPARTY_FREEIMAGE_LIBRARY_DIR="$FREEIMAGE_PREFIX/lib" \
  -D3RDPARTY_RAPIDJSON_DIR="$FAKE_USR" \
  -D3RDPARTY_RAPIDJSON_INCLUDE_DIR="$FAKE_USR/include" \
  -D3RDPARTY_TBB_DIR="$FAKE_USR" \
  -D3RDPARTY_TBB_INCLUDE_DIR="$FAKE_USR/include" \
  -D3RDPARTY_TBB_LIBRARY_DIR="$FAKE_USR/lib" \
  -D3RDPARTY_DRACO_DIR="$FAKE_USR" \
  -D3RDPARTY_DRACO_INCLUDE_DIR="$FAKE_USR/include" \
  -D3RDPARTY_DRACO_LIBRARY_DIR="$FAKE_USR/lib" \
  -DINSTALL_TCL=ON \
  -DINSTALL_TK=ON \
  -DINSTALL_FREETYPE=ON \
  -DINSTALL_FREEIMAGE=ON \
  -DINSTALL_TBB=ON

log "Compilando OpenCASCADE con $JOBS nucleos"
cmake --build . --parallel "$JOBS"

log "Instalando OpenCASCADE en fake_root"
DESTDIR="$DESTDIR" cmake --install .

log "Creando wrapper drawenv"
cat > "$FAKE_USR/bin/drawenv" <<EOF
#!/data/data/com.termux/files/usr/bin/bash
export APP_PREFIX="$APP_PREFIX"
export DESTDIR="$DESTDIR"
export FAKE_USR="$FAKE_USR"
export TMX_PREFIX="$TMX_PREFIX"
export LD_LIBRARY_PATH="$FAKE_USR/lib:$TMX_PREFIX/lib:\${LD_LIBRARY_PATH:-}"
export TCL_LIBRARY="$FAKE_USR/lib/tcl8.6"
export TK_LIBRARY="$FAKE_USR/lib/tk8.6"
export TCLLIBPATH="$FAKE_USR/lib $FAKE_USR/lib/tcl8.6 $FAKE_USR/lib/tk8.6"
exec "$FAKE_USR/bin/DRAWEXE" "\$@"
EOF
chmod +x "$FAKE_USR/bin/drawenv"

log "Verificando binarios y librerias"
find "$FAKE_USR/bin" -maxdepth 1 \( -name 'DRAWEXE*' -o -name 'draw*' -o -name 'TK*' \) | sort || true
need_file "$FAKE_USR/lib/libTKernel.so"
need_file "$FAKE_USR/lib/libTKBRep.so"
need_file "$FAKE_USR/lib/libTKTopAlgo.so"
[ -x "$FAKE_USR/bin/DRAWEXE" ] || die "No se genero $FAKE_USR/bin/DRAWEXE."

log "Verificando alineacion ELF 16KB (OCCT)"
while IFS= read -r lib; do
  check_elf_16k "$lib"
done < <(find "$FAKE_USR/lib" -maxdepth 1 -name 'libTK*.so*' -type f -print)
check_elf_16k "$FAKE_USR/bin/DRAWEXE"

log "Verificando runtime Tcl/Tk"
need_file "$FAKE_USR/lib/tcl8.6/init.tcl"
need_file "$FAKE_USR/lib/tk8.6/tk.tcl"

log "OpenCASCADE ${OCCT_VERSION} instalado y verificado en $FAKE_USR"
