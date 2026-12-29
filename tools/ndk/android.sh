#!/usr/bin/env bash
# Herramientas y directorios privados para una sola arquitectura.
set -euo pipefail
tools_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo="$(cd "$tools_dir/../.." && pwd)"
work="${CAE_BUILD_ROOT:-/tmp/cae-android-$UID}"
ndk="${ANDROID_NDK_HOME:-${ANDROID_SDK_ROOT:-/tmp/android-sdk}/ndk/30.0.16248370}"
toolchain="$ndk/toolchains/llvm/prebuilt/linux-x86_64"
bin="$toolchain/bin"
abi="${1:?Indica la ABI Android}"
api=24
case "$abi" in
  arm64-v8a)   cpu=aarch64; triple=aarch64-linux-android; gnu=aarch64-linux-gnu ;;
  armeabi-v7a) cpu=armv7a; triple=armv7a-linux-androideabi; gnu=arm-linux-gnueabi ;;
  x86_64)      cpu=x86_64; triple=x86_64-linux-android; gnu=x86_64-linux-gnu ;;
  x86)         cpu=i686; triple=i686-linux-android; gnu=i686-linux-gnu ;;
  riscv64)     cpu=riscv64; triple=riscv64-linux-android; gnu=riscv64-linux-gnu; api=37 ;;
  *) echo "ABI desconocida: $abi" >&2; exit 2 ;;
esac
jobs="${JOBS:-$(nproc)}"
target="$triple$api"
src="$work/src"
build="$work/build/$abi"
prefix="$work/prefix/$abi"
test -x "$bin/$target-clang" || { echo "No existe el compilador $bin/$target-clang" >&2; exit 2; }
mkdir -p "$build" "$prefix"/{include,lib,bin} "$work/logs"
stl_dir="${triple/armv7a-/arm-}"
if [[ ! -s "$prefix/lib/libc++_shared.so" && -s "$toolchain/sysroot/usr/lib/$stl_dir/libc++_shared.so" ]]; then
  install -m 644 "$toolchain/sysroot/usr/lib/$stl_dir/libc++_shared.so" "$prefix/lib/libc++_shared.so"
fi
export CC="$bin/$target-clang" CXX="$bin/$target-clang++"
export AR="$bin/llvm-ar" RANLIB="$bin/llvm-ranlib" STRIP="$bin/llvm-strip" READELF="$bin/llvm-readelf"
export PKG_CONFIG_LIBDIR="$prefix/lib/pkgconfig" PKG_CONFIG_PATH=
flags="-fPIC -ffunction-sections -fdata-sections -ffile-prefix-map=$work=. -D__BIONIC_NO_PAGE_SIZE_MACRO"
ldflags="-Wl,-z,max-page-size=16384,-z,relro,-z,now,--gc-sections,--no-undefined"
cmake_args=(-G Ninja "-DCMAKE_TOOLCHAIN_FILE=$ndk/build/cmake/android.toolchain.cmake"
  "-DANDROID_ABI=$abi" "-DANDROID_PLATFORM=android-$api" -DANDROID_STL=c++_shared
  -DCMAKE_BUILD_TYPE=Release -DCMAKE_POSITION_INDEPENDENT_CODE=ON -DCMAKE_SKIP_RPATH=ON
  "-DCMAKE_C_FLAGS=$flags" "-DCMAKE_CXX_FLAGS=$flags"
  "-DCMAKE_SHARED_LINKER_FLAGS=$ldflags" "-DCMAKE_MODULE_LINKER_FLAGS=$ldflags"
  "-DCMAKE_EXE_LINKER_FLAGS=$ldflags"
  "-DCMAKE_INSTALL_PREFIX=$prefix" "-DCMAKE_PREFIX_PATH=$prefix" "-DCMAKE_FIND_ROOT_PATH=$prefix"
  -DCMAKE_POLICY_VERSION_MINIMUM=3.5 -DCMAKE_EXPORT_COMPILE_COMMANDS=ON)
