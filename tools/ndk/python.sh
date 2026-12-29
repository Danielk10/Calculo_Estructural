#!/usr/bin/env bash
source "$(dirname "$0")/android.sh" "$@"
hostpy="$work/host/py311/bin/python3.11"
"$hostpy" -c 'import sys; assert sys.version_info[:3] == (3,11,18)'
host="${triple/armv7a-/arm-}"
export CFLAGS="$flags -O1 -I$prefix/include" CXXFLAGS="$flags -O1 -I$prefix/include"
export LDFLAGS="$ldflags -L$prefix/lib"
if [[ ! -s "$prefix/lib/libffi.a" ]]; then
    mkdir -p "$build/ffi"
    (
      cd "$build/ffi"
      "$src/ffi/configure" --host="$host" --build="$(gcc -dumpmachine)" --prefix="$prefix" \
        --disable-shared --enable-static --disable-docs
      make -j"$jobs"
      make install
    )
fi
mkdir -p "$build/python"
cd "$build/python"
cat >config.site <<'SITE'
ac_cv_file__dev_ptmx=yes
ac_cv_file__dev_ptc=no
ac_cv_buggy_getaddrinfo=no
ac_cv_have_long_long_format=yes
ac_cv_func_getentropy=no
ac_cv_func_getrandom=no
ac_cv_func_sem_open=no
SITE
export CONFIG_SITE="$PWD/config.site" MODULE_BUILDTYPE=static
export LDFLAGS="$LDFLAGS -Wl,--exclude-libs,libffi.a -lm"
if [[ ! -s Makefile ]]; then
    "$src/python/configure" --host="$host" --build="$(gcc -dumpmachine)" \
      --with-build-python="$hostpy" --prefix=/usr --enable-shared --without-static-libpython \
      --without-ensurepip --disable-test-modules --with-system-ffi --without-c-locale-coercion
fi
# En CPython 3.11 Setup.stdlib todavía no se incluye automáticamente.
# Los módulos nativos van dentro de libpython y la biblioteca Python en assets.
{ cat "$tools_dir/Setup.android"; sed '/^grp /d; /^ossaudiodev /d; /^\*shared\*/,$d' Modules/Setup.stdlib; } > Modules/Setup.android
if ! cmp -s Modules/Setup.android Modules/Setup.local; then cp Modules/Setup.android Modules/Setup.local; fi
make -j"$jobs" INSTSONAME=libpython3_11.so libpython3.11.so python pybuilddir.txt
install -m 755 libpython3_11.so "$prefix/lib/"
ln -sf libpython3_11.so "$prefix/lib/libpython3.11.so"
install -m 755 python "$prefix/bin/python3.11"
mkdir -p "$prefix/include/python3.11"
cp -a "$src/python/Include/." "$prefix/include/python3.11/"
cp pyconfig.h "$prefix/include/python3.11/"
cp "$(cat pybuilddir.txt)"/_sysconfigdata_*.py "$prefix/lib/"
"$READELF" -d "$prefix/bin/python3.11" | grep NEEDED
