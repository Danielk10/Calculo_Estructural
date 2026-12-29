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
fi_common="$flags -O2 -DFREEIMAGE_LIB -DNO_LCMS -DDISABLE_PERF_MEASUREMENT -DPNG_ARM_NEON_OPT=0 -DPNG_POWERPC_VSX_OPT=0 -DPNG_MIPS_MSA_OPT=0 -DPNG_INTEL_SSE_OPT=0 -D__ANSI__ -Wno-implicit-function-declaration -Wno-narrowing -Wno-register -Wno-deprecated-declarations -Wno-incompatible-pointer-types"
fi_cflags="$fi_common -std=gnu99"
fi_cxxflags="$fi_common -std=gnu++14"

# Parche de compatibilidad Bionic/Android (swab y _byteswap en LibRaw/JXR si aplica)
if grep -q 'defined(__ANDROID__)' Source/LibRawLite/src/libraw_cxx.cpp 2>/dev/null; then :; fi
# En FreeImage 3.18.0 + Clang 21, Source/OpenEXR/IlmImf/ImfPxr24Compressor.cpp usa std::byte en C++17; con -std=gnu++14 compila limpio.
# En LibJXR, evitar conflicto de macro min/max o _byteswap_ulong en Linux/Android
python3 - <<'PY'
from pathlib import Path
# 1. Evitar conflicto de swab en Android API < 28 (Bionic lo declara en unistd.h desde API 28)
p = Path("Source/LibRawLite/internal/dcraw_common.cpp")
if p.exists():
    txt = p.read_text(errors="ignore")
    if "/* ANDROID_SWAB_SHIM */" not in txt:
        shim = """/* ANDROID_SWAB_SHIM */
#if defined(__ANDROID__) && (__ANDROID_API__ < 28)
#include <stdint.h>
static inline void freeimage_android_swab(const void *from, void *to, ssize_t n) {
    const uint8_t *src = (const uint8_t *)from;
    uint8_t *dst = (uint8_t *)to;
    for (ssize_t i = 0; i + 1 < n; i += 2) {
        dst[i] = src[i + 1];
        dst[i + 1] = src[i];
    }
}
#define swab freeimage_android_swab
#endif
"""
        p.write_text(shim + txt)
PY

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
