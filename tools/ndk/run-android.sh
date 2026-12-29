#!/usr/bin/env bash
# Para pruebas Linux con qemu-user y el linker de una imagen oficial de Android.
source "$(dirname "$0")/android.sh" "$1"
shift
ulimit -c 0
bits=64
case $abi in
  arm64-v8a) qemu=qemu-aarch64 ;;
  armeabi-v7a) qemu=qemu-arm; bits= ;;
  x86) qemu=qemu-i386; bits= ;;
  x86_64) qemu=qemu-x86_64 ;;
  riscv64) qemu=qemu-riscv64 ;;
esac
root="${BIONIC_ROOT:-$work/bionic/$abi}"
if [[ "$abi" == x86 && ! -d "$root" ]]; then root="$work/bionic/x86_64"; fi
if "$READELF" -lW "$1" | grep -q INTERP; then
    test -e "$root/system/bin/linker$bits" || { echo "Falta linker$bits en $root/system/bin" >&2; exit 1; }
fi
runtime="${RUNTIME_LIBS:-$prefix/lib}"
pypath="${RUNTIME_PYTHONPATH:-$src/python/Lib:$prefix/lib}"
mkdir -p "$build/tmp"
prefix_cmd=()
if [[ "$abi" == x86 || "$abi" == armeabi-v7a ]] && (( $$ > 32768 )); then
  # Bionic API 24 de 32 bits almacena TID en 16 bits en mutex internos; un PID > 65535
  # del anfitrión bloquea el arranque bajo qemu-user si no se usa un PID namespace limpio.
  if unshare -Urpf --mount-proc true 2>/dev/null; then
    prefix_cmd=(unshare -Urpf --mount-proc)
  fi
fi
exec timeout "${TIMEOUT:-90}" "${prefix_cmd[@]}" "$qemu" -L "$root" \
  -E ANDROID_DATA=/data -E ANDROID_ROOT=/system -E HOME="$build/tmp" -E TMPDIR="$build/tmp" \
  -E LD_LIBRARY_PATH="$runtime:/system/lib$bits" -E PYTHONHOME="$prefix" \
  -E PYTHONDONTWRITEBYTECODE=1 -E PYTHONNOUSERSITE=1 -E PYTHONPATH="$pypath" "$@"
