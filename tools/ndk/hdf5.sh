#!/usr/bin/env bash
source "$(dirname "$0")/android.sh" "$@"
cmake -S "$src/hdf5" -B "$build/hdf5" "${cmake_args[@]}" \
  -DCMAKE_C_FLAGS_RELEASE="-O2 -DNDEBUG" -DBUILD_SHARED_LIBS=ON -DBUILD_STATIC_LIBS=OFF \
  -DBUILD_TESTING=OFF -DHDF5_BUILD_EXAMPLES=OFF -DHDF5_BUILD_TOOLS=OFF \
  -DHDF5_BUILD_CPP_LIB=OFF -DHDF5_BUILD_FORTRAN=OFF -DHDF5_BUILD_HL_LIB=ON \
  -DHDF5_ENABLE_PARALLEL=OFF -DHDF5_ENABLE_Z_LIB_SUPPORT=ON -DHDF5_ENABLE_SZIP_SUPPORT=OFF \
  -DHDF5_ENABLE_PLUGIN_SUPPORT=OFF -DHDF5_BUILD_UTILS=OFF -DHDF5_BUILD_JAVA=OFF \
  -DHDF5_ENABLE_DEPRECATED_SYMBOLS=ON -DHDF5_ALLOW_EXTERNAL_SUPPORT=NO
cmake --build "$build/hdf5" --parallel "$jobs"
cmake --install "$build/hdf5"
test -s "$prefix/lib/libhdf5.so"
test -s "$prefix/lib/libhdf5_hl.so"
