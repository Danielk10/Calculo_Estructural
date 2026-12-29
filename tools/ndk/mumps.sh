#!/usr/bin/env bash
# MUMPS 5.7.3 secuencial (libseq), interfaz MUMPS_INT de 32 bits y
# ordenación METIS/SCOTCH/PORD de 64 bits. Comparte libgfortran.so y
# libgomp.so únicas por proceso para evitar tablas de E/S duplicadas.
source "$(dirname "$0")/fortran.sh" "$@"
for dep in "$prefix/lib/libmetis.so" "$prefix/lib/libscotch.so" \
           "$prefix/lib/libscotcherr.so" "$prefix/lib/libesmumps.so" \
           "$prefix/lib/libopenblas.so" "$prefix/lib/libgfortran.so" \
           "$prefix/lib/libgomp.so"; do
  test -s "$dep" || { echo "Falta dependencia: $dep" >&2; exit 1; }
done
mumps="$build/mumps"
mkdir -p "$mumps" "$mumps/lib"
# Sincroniza los archivos fuente sin borrar objetos ya compilados si se reanuda.
cp -an "$src/mumps/." "$mumps/"
cat > "$mumps/Makefile.inc" <<EOF
LPORDDIR    = \$(topdir)/PORD/lib
IPORD       = -I\$(topdir)/PORD/include
LPORD       = -L\$(LPORDDIR) -lpord
IMETIS      = -I$prefix/include
LMETIS      = -L$prefix/lib -lmetis
ISCOTCH     = -I$prefix/include
LSCOTCH     = -L$prefix/lib -lesmumps -lscotch -lscotcherr
ORDERINGSF  = -Dmetis -Dpord -Dscotch
ORDERINGSC  = -Dmetis -Dpord -Dscotch
IORDERINGSF = \$(ISCOTCH)
IORDERINGSC = \$(IMETIS) \$(IPORD) \$(ISCOTCH)
CDEFS       = -DAdd_
CC          = $CC
OPTC        = $flags -O2 -DNDEBUG -Wno-error=implicit-function-declaration -Wno-format -Wno-absolute-value -I$prefix/include -I$mumps/libseq
FC          = $FC
FL          = $FC
OPTF        = -fPIC -O2 -cpp -fallow-argument-mismatch -w -I$mumps/libseq -I$prefix/include
OPTL        = -O2
INCPAR      =
LIBPAR      =
INCSEQ      = -I\$(topdir)/libseq
LIBSEQ      = -L\$(topdir)/libseq -lmpiseq
LIBSEQNEEDED = libseqneeded
LIBBLAS     = -L$prefix/lib -lopenblas
LIBOTHERS   = -lpthread
AR          = $AR vr 
RANLIB      = $RANLIB
OUTC        = -o 
OUTF        = -o 
RM          = rm -f
LIBEXT      = .a
LIBEXT_SHARED = .so
SHARED_OPT  = -shared
PLAT        =
EOF
(
  cd "$mumps"
  make -j"$jobs" prerequisites
  cd "$mumps/src"
  make -j"$jobs" libcommon
  for arith in s d c z; do
    make -j"$jobs" "$arith"
  done
)
for lib in libmumps_common libpord libsmumps libdmumps libcmumps libzmumps; do
  test -s "$mumps/lib/$lib.a" || { echo "Falta $lib.a" >&2; exit 1; }
done
test -s "$mumps/libseq/libmpiseq.a" || { echo "Falta libmpiseq.a" >&2; exit 1; }

install -m 644 "$mumps/libseq/libmpiseq.a" "$prefix/lib/"

# libpord es C puro.
"$CC" $ldflags -shared -Wl,-soname,libpord.so -o "$prefix/lib/libpord.so" \
  -Wl,--whole-archive "$mumps/lib/libpord.a" -Wl,--no-whole-archive -lm
test -s "$prefix/lib/libpord.so"

# libmpiseq comparte libgfortran.so única.
"$CC" $ldflags -shared -Wl,-soname,libmpiseq.so -o "$prefix/lib/libmpiseq.so" \
  -Wl,--whole-archive "$mumps/libseq/libmpiseq.a" -Wl,--no-whole-archive \
  -L"$prefix/lib" -lgfortran -lm -ldl
test -s "$prefix/lib/libmpiseq.so"

link_so() {
  local name="$1" extra="$2"
  local out="$prefix/lib/$name.so"
  local tmp="$build/mumps/link-$name"
  rm -rf "$tmp"; mkdir -p "$tmp"
  (cd "$tmp" && "$AR" x "$mumps/lib/$name.a")
  # shellcheck disable=SC2086
  "$CC" $ldflags -shared -Wl,-soname,"$name.so" -o "$out" "$tmp"/*.o $extra \
    -L"$prefix/lib" -lpord -lesmumps -lscotch -lscotcherr -lmetis -lopenblas \
    -lmpiseq -lgfortran -lgomp -lm -lz -ldl
  rm -rf "$tmp"
  test -s "$out"
}
link_so libmumps_common ""
for arith in s d c z; do
  link_so "lib${arith}mumps" "-L$prefix/lib -lmumps_common"
done

install -m 644 "$mumps/include/"*.h "$prefix/include/"
mkdir -p "$prefix/include_seq"
install -m 644 "$mumps/libseq/"*.h "$prefix/include_seq/"
printf '%s\n' "5.7.3" > "$prefix/include/MUMPS_VERSION_INFO"

for f in pord mpiseq mumps_common dmumps zmumps smumps cmumps; do
  test -s "$prefix/lib/lib$f.so"
  if "$READELF" -d "$prefix/lib/lib$f.so" | grep -q 'libomp\.so'; then
    echo "lib$f.so no debe depender de libomp.so" >&2; exit 1
  fi
done
"$bin/llvm-nm" -D --defined-only "$prefix/lib/libmumps_common.so" > "$build/mumps/exports"
for sym in mumps_metis_kway_64_ mumps_scotch_64_ mumps_pordf_; do
  grep -Eq " [Tt] $sym$" "$build/mumps/exports" \
    || { echo "Falta $sym en libmumps_common.so" >&2; exit 1; }
done

# Verificar tamaños de enteros C y Fortran en tiempo de compilación.
cat > "$mumps/check_int.c" <<'EOC'
#include "mumps_c_types.h"
_Static_assert(sizeof(MUMPS_INT) == 4, "MUMPS_INT must be 4 bytes");
_Static_assert(sizeof(MUMPS_INT8) == 8, "MUMPS_INT8 must be 8 bytes");
int main(void) { return 0; }
EOC
"$CC" -I"$prefix/include" -c "$mumps/check_int.c" -o "$mumps/check_int.o"
cat > "$mumps/check_fint.f90" <<'EOF'
program check_mumps_fint
  implicit none
  include "dmumps_struc.h"
  type(dmumps_struc) :: d
  integer, parameter :: chk_n(merge(1, -1, storage_size(d%n) == 32)) = 0
  integer, parameter :: chk_nnz(merge(1, -1, storage_size(d%nnz) == 64)) = 0
  print *, chk_n(1), chk_nnz(1)
end program check_mumps_fint
EOF
"$FC" -I"$prefix/include" -c "$mumps/check_fint.f90" -o "$mumps/check_fint.o"
rm -f "$mumps/check_int.c" "$mumps/check_int.o" "$mumps/check_fint.f90" "$mumps/check_fint.o"
