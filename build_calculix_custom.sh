#!/data/data/com.termux/files/usr/bin/bash
set -euo pipefail

# ---------- Configuracion autocontenida ----------
# CalculiX 2.24 con SPOOLES MT, ARPACK, OpenBLAS y OpenMP (libgomp).
# No instala paquetes: todas las dependencias deben existir en fake_root.
export APP_PREFIX="${APP_PREFIX:-/data/data/com.diamon.civil/files/usr}"
export DESTDIR="${DESTDIR:-${DEST_DIR:-$HOME/fake_root}}"
export FAKE_USR="${FAKE_USR:-$DESTDIR$APP_PREFIX}"
export TMX_PREFIX="${TMX_PREFIX:-/data/data/com.termux/files/usr}"
JOBS="${JOBS:-$(nproc)}"

CALCULIX_VERSION="${CALCULIX_VERSION:-2.24}"
CALCULIX_TAR="ccx_${CALCULIX_VERSION}.src.tar.bz2"
CALCULIX_URL="https://www.dhondt.de/${CALCULIX_TAR}"
CALCULIX_SHA256="${CALCULIX_SHA256:-99fb4f9b0ec19b100a914c3a097ea1e7f0c22f715b96338acc4a66b63306a2e2}"

log() {
  printf '\n=== %s ===\n' "$*"
}

warn() {
  printf 'ADVERTENCIA: %s\n' "$*" >&2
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
  command -v readelf >/dev/null 2>&1 || die "Falta readelf (binutils)."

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
    echo "# CalculiX: $CALCULIX_VERSION"
    local v
    for v in APP_PREFIX DESTDIR FAKE_USR TMX_PREFIX JOBS CC CXX FC \
             CFLAGS CXXFLAGS FFLAGS CPATH CPLUS_INCLUDE_PATH LDFLAGS \
             PKG_CONFIG_PATH LD_LIBRARY_PATH PATH; do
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
need_cmd wget tar make clang gfortran readelf sha256sum nproc
need_file "$FAKE_USR/lib/libopenblas.so"
need_file "$FAKE_USR/lib/libarpack.a"
need_file "$FAKE_USR/lib/libspooles.a"
need_file "$FAKE_USR/lib/libspoolesMT.a"
export CC="${CC:-clang}"
export CXX="${CXX:-clang++}"
export FC="${FC:-gfortran}"

log "Descargando CalculiX $CALCULIX_VERSION"
rm -rf "$HOME/CalculiX"
mkdir -p "$HOME/CalculiX"
cd "$HOME/CalculiX" || die "No se pudo entrar en $HOME/CalculiX"
wget -O "$CALCULIX_TAR" "$CALCULIX_URL"
echo "$CALCULIX_SHA256  $CALCULIX_TAR" | sha256sum -c -
tar -xjf "$CALCULIX_TAR"
rm -f "$CALCULIX_TAR"

SRC_DIR="$HOME/CalculiX/CalculiX/ccx_${CALCULIX_VERSION}/src"
[ -d "$SRC_DIR" ] || die "El archivo de CalculiX no contiene $SRC_DIR."
cd "$SRC_DIR" || die "No se pudo entrar en $SRC_DIR"

log "Aplicando parches necesarios"

# 1) OpenMP: reemplazo de use omp_lib porque omp_lib.mod no está disponible
sed -i 's/use omp_lib/include "omp_lib.h"/gI' ./*.f
cat > omp_lib.h <<'EOF'
      integer omp_get_num_threads
      integer omp_get_thread_num
      integer omp_get_max_threads
      external omp_set_num_threads
EOF

# 1b) En Fortran, "implicit none" debe preceder a cualquier declaración.
#     Al convertir "use omp_lib" en un include, en algunos archivos el
#     include quedó antes de "implicit none". Se mueve detrás para que
#     gfortran no lo interprete como una declaración previa.
for f in ./*.f; do
  grep -q 'include "omp_lib.h"' "$f" || continue
  inc_line="$(grep -n 'include "omp_lib.h"' "$f" | head -n1 | cut -d: -f1 || true)"
  imp_line="$(grep -niE '^[[:space:]]*implicit[[:space:]]+none[[:space:]]*$' "$f" \
    | head -n1 | cut -d: -f1 || true)"
  if [ -n "$inc_line" ] && [ -n "$imp_line" ] && [ "$inc_line" -lt "$imp_line" ]; then
    sed -i -e "${inc_line}d" \
      -e "${imp_line}a\\      include \"omp_lib.h\"" "$f"
  fi
done

# 2) matvec_struct.f: quitar IMPLICIT NONE
sed -i '/IMPLICIT[[:space:]][[:space:]]*NONE/Id' matvec_struct.f

# 3) readnewmesh.c: NO se parchea en 2.24.
#    readnewmesh() ya termina con "return;" y el unico "return NULL;" pertenece
#    a genratiomt(), que devuelve void *. Sustituirlo por "return;" romperia
#    la compilacion y el callback de multithreading.

log "Generando Makefile_android"

# -ffile-prefix-map elimina el prefijo de fake_root de las rutas embebidas.
# Se usa libgomp (GNU OpenMP) para C y Fortran: gfortran ya enlaza ese runtime
# y asi se evita mezclar libgomp con libomp en el mismo ejecutable.
COMMON_CFLAGS="-Wall -O2 -fPIC -fPIE -ffile-prefix-map=$DESTDIR= -I$FAKE_USR/include -I$FAKE_USR/include/spooles -I$TMX_PREFIX/include -fopenmp=libgomp -pthread -DARCH=\"Linux\" -DSPOOLES -DARPACK -DMATRIXSTORAGE -DNETWORKOUT -DUSE_MT"
COMMON_FFLAGS="-Wall -O2 -fPIC -fPIE -cpp -fallow-argument-mismatch -Wno-error -fopenmp"
COMMON_LDFLAGS="-pie -Wl,-z,max-page-size=16384 -Wl,-z,common-page-size=16384 -L$FAKE_USR/lib -L$TMX_PREFIX/lib -fopenmp -pthread"
LIBS="$FAKE_USR/lib/libarpack.a $FAKE_USR/lib/libspoolesMT.a $FAKE_USR/lib/libspooles.a -lopenblas -lm -lc"

rm -f Makefile_android
printf '.c.o :
\t$(CC) $(CFLAGS) -c $<
' >> Makefile_android
printf '.f.o :
\t$(FC) $(FFLAGS) -c $<

' >> Makefile_android
printf 'include Makefile.inc

' >> Makefile_android
printf 'SCCXMAIN = ccx_%s.c
' "$CALCULIX_VERSION" >> Makefile_android
printf 'OCCXF = $(SCCXF:.f=.o)
' >> Makefile_android
printf 'OCCXC = $(SCCXC:.c=.o)
' >> Makefile_android
printf 'OCCXMAIN = $(SCCXMAIN:.c=.o)

' >> Makefile_android
# Enlazar con gfortran (FC): aporta libgfortran y resuelve los simbolos Fortran.
printf 'ccx_%s: $(OCCXMAIN) ccx_%s.a
\t$(FC) $(LDFLAGS) -o $@ $(OCCXMAIN) ccx_%s.a $(LIBS)

' "$CALCULIX_VERSION" "$CALCULIX_VERSION" "$CALCULIX_VERSION" \
  >> Makefile_android
printf 'ccx_%s.a: $(OCCXF) $(OCCXC) buildinfo.o
\tar vr $@ $?

' "$CALCULIX_VERSION" >> Makefile_android
# buildinfo.c guarda la fecha de compilacion y no forma parte de SCCXC.
printf 'buildinfo.o: $(OCCXMAIN) $(OCCXF) $(OCCXC)
\t$(CC) $(CFLAGS) -c buildinfo.c

' >> Makefile_android

log "Compilando CalculiX $CALCULIX_VERSION con $JOBS nucleos"
make -f Makefile_android \
  CC="$CC" \
  FC="$FC" \
  CFLAGS="$COMMON_CFLAGS" \
  FFLAGS="$COMMON_FFLAGS" \
  LDFLAGS="$COMMON_LDFLAGS" \
  LIBS="$LIBS" \
  -j"$JOBS"

log "Instalando ccx en fake_root"
mkdir -p "$FAKE_USR/bin"
cp "$SRC_DIR/ccx_${CALCULIX_VERSION}" "$FAKE_USR/bin/ccx"
chmod 755 "$FAKE_USR/bin/ccx"

log "Verificando el ejecutable"
need_file "$FAKE_USR/bin/ccx"
check_elf_16k "$FAKE_USR/bin/ccx"

readelf -d "$FAKE_USR/bin/ccx" | grep NEEDED || true
readelf -d "$FAKE_USR/bin/ccx" | grep -Ei 'spooles|arpack|openblas|omp' || true

"$FAKE_USR/bin/ccx" -v 2>&1 | sed -n '1,8p' || true

log "CalculiX $CALCULIX_VERSION instalado en $FAKE_USR/bin/ccx"
