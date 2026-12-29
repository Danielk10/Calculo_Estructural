#!/usr/bin/env bash
# FreeImage 3.18.0 nativo Android NDK r30 (sin X11/Termux) para OCCT Image_AlienPixMap (PNG/JPEG/TIFF/BMP/WebP).
source "$(dirname "$0")/android.sh" "$@"

fb="$build/freeimage"
rm -rf "$fb"
mkdir -p "$fb"
unzip -q "$work/dl/freeimage.zip" -d "$fb"
fsrc="$fb/FreeImage"
test -f "$fsrc/Makefile.srcs" || { echo "No se encontró FreeImage/Makefile.srcs" >&2; exit 1; }
cd "$fsrc"

# Deshabilitar paths SIMD específicos de escritorio en libpng/libwebp y fijar C++14 para OpenEXR/LibRaw en Clang 21
# (NDK r30 ya provee swab() inline en <bits/swab.h> desde API 24).
fi_common="$flags -O2 -DFREEIMAGE_LIB -DNO_LCMS -DDISABLE_PERF_MEASUREMENT -DPNG_ARM_NEON_OPT=0 -DPNG_POWERPC_VSX_OPT=0 -DPNG_MIPS_MSA_OPT=0 -DPNG_INTEL_SSE_OPT=0 -D__ANSI__ -Wno-implicit-function-declaration -Wno-narrowing -Wno-register -Wno-deprecated-declarations -Wno-incompatible-pointer-types"
fi_cflags="$fi_common -std=gnu99"
fi_cxxflags="$fi_common -std=gnu++14"

make -f Makefile.gnu \
  CC="$CC" CXX="$CXX" AR="$AR" \
  CFLAGS="$fi_cflags \$(INCLUDE)" \
  CXXFLAGS="$fi_cxxflags \$(INCLUDE)" \
  LDFLAGS="$ldflags -Wl,-soname,libfreeimage.so -lm" \
  SHAREDLIB="libfreeimage.so" \
  VERLIBNAME="libfreeimage.so" \
  LIBNAME="libfreeimage.so" \
  libfreeimage.so -j"$jobs"

mkdir -p "$prefix/include" "$prefix/lib"
cp -f Source/FreeImage.h "$prefix/include/FreeImage.h"
cp -f libfreeimage.so "$prefix/lib/libfreeimage.so"
test -s "$prefix/include/FreeImage.h"
bash "$tools_dir/check-elf.sh" "$abi" "$prefix/lib/libfreeimage.so"
