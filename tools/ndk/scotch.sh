#!/usr/bin/env bash
# SCOTCH 7.0.4 y ESMUMPS con enteros de 64 bits. dummysizes se ejecuta en
# binario estático bajo qemu para calcular los tamaños reales de la ABI.
source "$(dirname "$0")/android.sh" "$@"
case "$abi" in
  arm64-v8a) emu=qemu-aarch64 ;;
  armeabi-v7a) emu=qemu-arm ;;
  x86) emu=qemu-i386 ;;
  x86_64) emu=qemu-x86_64 ;;
  riscv64) emu=qemu-riscv64 ;;
esac
emulator="$build/scotch-emulator.sh"
cat > "$emulator" <<EOS
#!/usr/bin/env bash
set -eu
case "$abi" in
  x86|armeabi-v7a)
    if unshare -Urpf --mount-proc true 2>/dev/null; then
      exec unshare -Urpf --mount-proc $emu "\$@"
    fi
    exec sudo -n unshare -pf --mount-proc $emu "\$@"
    ;;
  *) exec $emu "\$@" ;;
esac
EOS
chmod +x "$emulator"
cmake -S "$src/scotch" -B "$build/scotch" "${cmake_args[@]}" \
  -DCMAKE_C_FLAGS="$flags -DIDXSIZE64 -DINTSIZE64" \
  -DCMAKE_C_FLAGS_RELEASE="-O2 -DNDEBUG" \
  -DBUILD_SHARED_LIBS=ON -DINTSIZE=64 -DTHREADS=ON -DUSE_ZLIB=ON \
  -DPTHREAD_AFFINITY_LINUX_OK=OFF \
  -DUSE_LZMA=OFF -DUSE_BZ2=OFF -DBUILD_PTSCOTCH=OFF \
  -DBUILD_LIBESMUMPS=ON -DBUILD_LIBSCOTCHMETIS=OFF -DINSTALL_METIS_HEADERS=OFF \
  -DSCOTCH_DUMMYSIZES_EMULATOR="$emulator"
cmake --build "$build/scotch" --parallel "$jobs" \
  --target scotch scotcherr scotcherrexit scotch_h scotchf_h esmumps
for lib in libscotch libscotcherr libscotcherrexit libesmumps; do
  test -s "$build/scotch/lib/$lib.so" || { echo "Falta $lib.so" >&2; exit 1; }
  cp -a "$build/scotch/lib/$lib.so"* "$prefix/lib/"
done
install -m 644 "$build/scotch/src/include/scotch.h" "$prefix/include/"
install -m 644 "$build/scotch/src/include/scotchf.h" "$prefix/include/"
install -m 644 "$build/scotch/src/include/esmumps.h" "$prefix/include/"
test -s "$prefix/include/scotch.h"
grep -Eq 'typedef[[:space:]]+int64_t[[:space:]]+SCOTCH_Num' "$prefix/include/scotch.h" \
  || { echo "SCOTCH_Num no es de 64 bits" >&2; exit 1; }
grep -Eq 'typedef[[:space:]]+int64_t[[:space:]]+SCOTCH_Idx' "$prefix/include/scotch.h" \
  || { echo "SCOTCH_Idx no es de 64 bits" >&2; exit 1; }
"$bin/llvm-nm" -D --defined-only "$prefix/lib/libscotch.so" > "$build/scotch/exports"
for sym in SCOTCH_graphInit SCOTCH_graphBuild SCOTCH_graphOrder; do
  grep -q " $sym$" "$build/scotch/exports" \
    || { echo "Falta $sym en libscotch.so" >&2; exit 1; }
done
grep -Eq ' (esmumps|esmumpsv)$' <("$bin/llvm-nm" -D --defined-only "$prefix/lib/libesmumps.so") \
  || { echo "Falta esmumps en libesmumps.so" >&2; exit 1; }
