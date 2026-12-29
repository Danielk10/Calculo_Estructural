#!/usr/bin/env bash
# Usa la imagen local instalada con sdkmanager, sin modificarla ni redistribuirla.
source "$(dirname "$0")/android.sh" "$1"
sdk="${ANDROID_SDK_ROOT:-/tmp/android-sdk}"
disk="${2:-$sdk/system-images/android-$api/default/$abi/system.img}"
test -r "$disk" || { echo "Indica como segundo argumento la ruta al archivo system.img de Android." >&2; exit 2; }
bits=64
case "$abi" in armeabi-v7a|x86) bits= ;; esac
base="$work/bionic/$abi/system"
mkdir -p "$base/bin" "$base/lib$bits"
for path in "bin/linker$bits" lib"$bits"/lib{c,dl,m,log,z}.so; do
  file="$base/$path"
  debugfs -R "dump /$path $file" "$disk"
  test -s "$file"
  chmod 700 "$file"
done
