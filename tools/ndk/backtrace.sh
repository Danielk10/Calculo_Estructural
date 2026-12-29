#!/usr/bin/env bash
source "$(dirname "$0")/android.sh" "$@"
mkdir -p "$build/libbacktrace"
cd "$build/libbacktrace"
export CFLAGS="$flags -O2 -D_GNU_SOURCE" LDFLAGS="$ldflags"
export NM="$bin/llvm-nm" LD="$bin/ld" OBJDUMP="$bin/llvm-objdump"
if [[ ! -s Makefile ]]; then
  "$src/gcc/libbacktrace/configure" --build="$(gcc -dumpmachine)" --host="${triple/armv7a-/arm-}" \
    --prefix="$prefix" --disable-shared --enable-static --disable-multilib --disable-werror --with-pic
fi
make -j"$jobs" libbacktrace.la
install -m644 .libs/libbacktrace.a "$prefix/lib/"
