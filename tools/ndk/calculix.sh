#!/usr/bin/env bash
# CalculiX 2.24 (ccx) con SPOOLES MT, ARPACK-NG, OpenBLAS y libgomp.so/libgfortran.so únicas.
source "$(dirname "$0")/fortran.sh" "$@"

for dep in "$prefix/lib/libopenblas.so" "$prefix/lib/libarpack.a" \
           "$prefix/lib/libspooles.a" "$prefix/lib/libspoolesMT.a" \
           "$prefix/lib/libgfortran.so" "$prefix/lib/libgomp.so"; do
  test -s "$dep" || { echo "Falta dependencia de CalculiX: $dep" >&2; exit 1; }
done

cb="$build/calculix"
rm -rf "$cb"
mkdir -p "$cb"
tar -xjf "$work/dl/calculix.tar.bz2" -C "$cb"
src_dir="$cb/CalculiX/ccx_2.24/src"
test -d "$src_dir" || { echo "No se encontró $src_dir" >&2; exit 1; }
cd "$src_dir"

# 1) Reemplazar use omp_lib por include "omp_lib.h" (respetando implicit none)
sed -i 's/use omp_lib/include "omp_lib.h"/gI' ./*.f
cat > omp_lib.h <<'EOF'
      integer omp_get_num_threads
      integer omp_get_thread_num
      integer omp_get_max_threads
      external omp_set_num_threads
EOF
for f in ./*.f; do
  grep -q 'include "omp_lib.h"' "$f" || continue
  inc_line="$(grep -n 'include "omp_lib.h"' "$f" | head -n1 | cut -d: -f1 || true)"
  imp_line="$(grep -niE '^[[:space:]]*implicit[[:space:]]+none[[:space:]]*$' "$f" | head -n1 | cut -d: -f1 || true)"
  if [[ -n "$inc_line" && -n "$imp_line" && "$inc_line" -lt "$imp_line" ]]; then
    sed -i -e "${inc_line}d" -e "${imp_line}a\\      include \"omp_lib.h\"" "$f"
  fi
done
sed -i '/IMPLICIT[[:space:]][[:space:]]*NONE/Id' matvec_struct.f

rt_builtins="$("$CC" -rtlib=compiler-rt -print-libgcc-file-name 2>/dev/null || true)"
ccx_cflags="$flags -O2 -I$prefix/include -I$prefix/include/spooles -fopenmp=libgomp -DARCH=\"Linux\" -DSPOOLES -DARPACK -DMATRIXSTORAGE -DNETWORKOUT -DUSE_MT -Wno-implicit-function-declaration -Wno-incompatible-pointer-types"
ccx_fflags="-fPIC -O2 -cpp -fallow-argument-mismatch -w -fopenmp"
ccx_ldflags="$ldflags -L$prefix/lib -Wl,--push-state,--whole-archive,$rt_builtins,--pop-state"
ccx_libs="$prefix/lib/libarpack.a $prefix/lib/libspoolesMT.a $prefix/lib/libspooles.a $prefix/lib/libopenblas.so $prefix/lib/libgfortran.so $prefix/lib/libgomp.so -lm"

cat > Makefile_android <<'EOF'
.c.o :
	$(CC) $(CFLAGS) -c $<
.f.o :
	$(FC) $(FFLAGS) -c $<

include Makefile.inc

SCCXMAIN = ccx_2.24.c
OCCXF = $(SCCXF:.f=.o)
OCCXC = $(SCCXC:.c=.o)
OCCXMAIN = $(SCCXMAIN:.c=.o)

ccx_2.24: $(OCCXMAIN) ccx_2.24.a
	$(CC) $(LDFLAGS) -o $@ $(OCCXMAIN) ccx_2.24.a $(LIBS)

ccx_2.24.a: $(OCCXF) $(OCCXC) buildinfo.o
	$(AR) rcs $@ $?

buildinfo.o: $(OCCXMAIN) $(OCCXF) $(OCCXC)
	$(CC) $(CFLAGS) -c buildinfo.c
EOF

make -f Makefile_android \
  CC="$CC" FC="$FC" AR="$AR" \
  CFLAGS="$ccx_cflags" FFLAGS="$ccx_fflags" \
  LDFLAGS="$ccx_ldflags" LIBS="$ccx_libs" \
  -j"$jobs"

mkdir -p "$prefix/bin"
cp -f ccx_2.24 "$prefix/bin/ccx"
chmod 755 "$prefix/bin/ccx"
bash "$tools_dir/check-elf.sh" "$abi" "$prefix/bin/ccx"
