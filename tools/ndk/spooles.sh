#!/usr/bin/env bash
# SPOOLES 2.2 + corrección oficial de CalculiX 2.24 (estático MT, 100% NDK r30).
source "$(dirname "$0")/android.sh" "$@"

sb="$build/spooles"
rm -rf "$sb"
mkdir -p "$sb"
tar -xzf "$work/dl/spooles.tgz" -C "$sb"
tar -xjf "$work/dl/spooles-corr.tar.bz2" -C "$sb" --strip-components=4

test -f "$sb/Make.inc" || { echo "Falta Make.inc en SPOOLES" >&2; exit 1; }
test -f "$sb/I2Ohash/src/util.c" || { echo "No se aplicó corrección de SPOOLES" >&2; exit 1; }

cd "$sb"
sed -i 's/drawTree.c/draw.c/g' Tree/src/makeGlobalLib
sed -i 's|# cd misc/src|cd misc/src|g' makefile

sp_cflags="$flags -O2 -Wno-int-conversion -Wno-incompatible-pointer-types -Wno-implicit-function-declaration -Wno-deprecated-non-prototype"
sed -i "s|^ *CC =.*|  CC = $CC|g" Make.inc
sed -i "s|^ *OPTLEVEL =.*|  OPTLEVEL = -O2|g" Make.inc
sed -i "s|^ *CFLAGS =.*|  CFLAGS = \$(OPTLEVEL) $sp_cflags|g" Make.inc
sed -i "s|^ *AR =.*|  AR = $AR|g" Make.inc
sed -i "s|^ *RANLIB =.*|  RANLIB = $RANLIB|g" Make.inc
if grep -q "^ *LDFLAGS =" Make.inc; then
  sed -i "s|^ *LDFLAGS =.*|  LDFLAGS = $ldflags|g" Make.inc
else
  echo "  LDFLAGS = $ldflags" >> Make.inc
fi

make lib -j"$jobs"
(cd MT/src && make -j"$jobs")

mkdir -p "$prefix/include/spooles" "$prefix/lib"
find . -name '*.h' -print0 | tar --null -cf - -T - | (cd "$prefix/include/spooles" && tar -xf -)
cp -f spooles.a "$prefix/lib/libspooles.a"
cp -f MT/src/spoolesMT.a "$prefix/lib/libspoolesMT.a"
test -s "$prefix/lib/libspooles.a"
test -s "$prefix/lib/libspoolesMT.a"
