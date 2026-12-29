#!/usr/bin/env bash
# Tcl 8.6.19 compilado desde fuente para Android (sin Tk ni X11),
# 16 KiB PT_LOAD, sin RPATH/RUNPATH y con libtcl8.6.so + init.tcl.
source "$(dirname "$0")/android.sh" "$@"

bits_flag="--enable-64bit"
case "$abi" in
  armeabi-v7a|x86) bits_flag="--disable-64bit" ;;
esac

rm -rf "$build/tcl"
mkdir -p "$build/tcl"
cd "$build/tcl"

# Evitar enlaces a -lpthread/-lrt inexistentes en Bionic y forzar 16 KiB + SONAME.
export CC="$bin/$target-clang"
export CFLAGS="$flags -O2"
export LDFLAGS="$ldflags"
export ac_cv_func_strtod=yes
export tcl_cv_strtod_buggy=ok
export tcl_cv_strtod_unbroken=ok
export tcl_cv_strtoul_unbroken=ok
export ac_cv_func_memcmp_working=yes
export tcl_cv_type_64bit="long long"
export tcl_cv_sys_version=Linux-6.0

"$src/tcl/unix/configure" \
  --host="$triple" \
  --build="$(uname -m)-linux-gnu" \
  --prefix="$prefix" \
  --enable-shared \
  --enable-threads \
  --disable-symbols \
  --disable-rpath \
  --without-tzdata \
  "$bits_flag"

# Quitar cualquier -lpthread o -Wl,-rpath heredado y fijar SONAME + 16 KiB.
python3 - "$build/tcl/Makefile" "$ldflags" <<'PY'
import re, sys
path, ldflags = sys.argv[1], sys.argv[2]
txt = open(path).read()
txt = re.sub(r'(?m)^CC_SEARCH_FLAGS\s*=.*$', 'CC_SEARCH_FLAGS =', txt)
txt = re.sub(r'(?m)^LD_SEARCH_FLAGS\s*=.*$', 'LD_SEARCH_FLAGS =', txt)
txt = re.sub(r'(?m)^SHLIB_LD\s*=.*$', f'SHLIB_LD = ${{CC}} -shared -Wl,-soname,libtcl8.6.so {ldflags}', txt)
txt = txt.replace(' -lpthread', '').replace('-lpthread ', '')
# Solo compilar tclsh y libtcl8.6.so (sin paquetes externos opcionales que usan paths de host)
open(path, 'w').write(txt)
PY

make -j"$jobs" binaries libraries
make install-binaries install-libraries install-headers install-private-headers

# tclsh8.6 -> tclsh y garantizar init.tcl
if [[ -x "$prefix/bin/tclsh8.6" && ! -e "$prefix/bin/tclsh" ]]; then
  ln -sf tclsh8.6 "$prefix/bin/tclsh"
fi
if [[ ! -s "$prefix/lib/tcl8.6/init.tcl" ]]; then
  mkdir -p "$prefix/lib/tcl8.6"
  cp -a "$src/tcl/library/." "$prefix/lib/tcl8.6/"
fi

test -s "$prefix/lib/libtcl8.6.so"
test -s "$prefix/lib/tcl8.6/init.tcl"
test -s "$prefix/include/tcl.h"
bash "$tools_dir/check-elf.sh" "$abi" "$prefix/lib/libtcl8.6.so" "$prefix/bin/tclsh8.6"
