#!/usr/bin/env bash
source "$(dirname "$0")/fortran.sh" "$@"
mkdir -p "$build/gomp"
cd "$build/gomp"
export CFLAGS="$flags -O2 -D_GNU_SOURCE -Wno-unknown-attributes"
export LDFLAGS="$ldflags" NM="$bin/llvm-nm" LD="$bin/ld" OBJDUMP="$bin/llvm-objdump"
export gcc_cv_have_tls=no ac_cv_func_pthread_create=yes
if [[ ! -s Makefile || "$tools_dir/gomp.sh" -nt Makefile ]]; then
    "$src/gcc/libgomp/configure" --build="$(gcc -dumpmachine)" --host="${triple/armv7a-/arm-}" \
      --prefix="$prefix" --disable-shared --enable-static --disable-multilib --disable-werror --with-toolexeclibdir="$prefix/lib" \
      --disable-tls --disable-linux-futex \
      --disable-symvers --with-pic
fi
make -j"$jobs" libgomp.la
install -m 644 .libs/libgomp.a "$prefix/lib/"
install -m 644 omp.h "$prefix/include/"
"$CC" -shared $ldflags -Wl,-soname,libgomp.so -o "$prefix/lib/libgomp.so" \
  -Wl,--whole-archive "$prefix/lib/libgomp.a" -Wl,--no-whole-archive -ldl -lm
test -s "$prefix/lib/libgomp.so"
