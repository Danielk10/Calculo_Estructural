#!/usr/bin/env bash
source "$(dirname "$0")/fortran.sh" "$@"
if [[ ! -s "$prefix/lib/libbacktrace.a" ]]; then bash "$tools_dir/backtrace.sh" "$abi"; fi
mkdir -p "$build/libgfortran" "$build/libgcc" "$build/../gcc"
cd "$build/libgfortran"
export CFLAGS="$flags -O2 -D_GNU_SOURCE -Wno-unknown-attributes"
export FCFLAGS="-fPIC -O2"
export LDFLAGS="$ldflags" NM="$bin/llvm-nm" LD="$bin/ld" OBJDUMP="$bin/llvm-objdump"
export gcc_cv_have_tls=no
if [[ ! -s Makefile || "$tools_dir/libgfortran.sh" -nt Makefile ]]; then
  "$src/gcc/libgfortran/configure" --build="$(gcc -dumpmachine)" --host="${triple/armv7a-/arm-}" \
    --prefix="$prefix" --disable-shared --enable-static --disable-multilib --disable-werror \
    --disable-libquadmath-support --disable-symvers --disable-tls --with-pic
fi
cp "$src/gcc/libgcc/gthr-posix.h" gthr-default.h
# El solver usa reales de 4 y 8 bytes. En Android x86 long double difiere
# del tipo extendido que el compilador cruzado de Linux presupone.
if [[ "$abi" == x86* ]]; then
  sed -i "s/'4 8 10 16'/'4 8'/g" Makefile
  make fpu-target.h
  # %v es un modificador propio de GCC para AVX. El NDK usa aquí SSE.
  sed -i 's/%vstmxcsr/stmxcsr/g; s/%vldmxcsr/ldmxcsr/g' fpu-target.h
fi
# Generar cabeceras antes de la biblioteca sin construir el backend coarray de Linux.
printf '%s\n' 'include Makefile' 'runtime-headers: $(BUILT_SOURCES)' > headers.mk
make -j"$jobs" -f headers.mk runtime-headers
make -j"$jobs" libgfortran.la
install -m644 .libs/libgfortran.a "$prefix/lib/"
"$CC" -shared $ldflags -Wl,-soname,libgfortran.so -o "$prefix/lib/libgfortran.so" \
  -Wl,--whole-archive "$prefix/lib/libgfortran.a" -Wl,--no-whole-archive \
  "$prefix/lib/libbacktrace.a" -lm -ldl
test -s "$prefix/lib/libgfortran.so"
