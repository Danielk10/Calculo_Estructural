#!/usr/bin/env bash
# Valida ELF Android: alineación >= 16 KiB en cada PT_LOAD, SONAME sin versión,
# ausencia de RPATH/RUNPATH, ausencia de glibc/libstdc++/libomp y rutas del anfitrión.
source "$(dirname "$0")/android.sh" "$1"
shift
if (( $# == 0 )); then
  echo "Uso: check-elf.sh <abi> <archivo-elf> [...]" >&2
  exit 2
fi
fail=0
for f in "$@"; do
  if [[ ! -f "$f" ]]; then
    echo "FALTA: $f" >&2; fail=1; continue
  fi
  if [[ -L "$f" ]]; then continue; fi
  # Alineación >= 16384 en cada PT_LOAD
  loads=0
  while read -r align; do
    [[ -n "$align" ]] || continue
    loads=$((loads + 1))
    if (( align < 16384 )); then
      echo "ERROR 16KB ($align): $f" >&2; fail=1
    fi
  done < <("$READELF" -lW "$f" | awk '$1 == "LOAD" {print $NF}')
  if (( loads == 0 )); then
    echo "ERROR sin LOAD: $f" >&2; fail=1
  fi
  dyn="$("$READELF" -d "$f" 2>/dev/null || true)"
  if printf '%s\n' "$dyn" | grep -qE '\((RPATH|RUNPATH)\)'; then
    echo "ERROR RPATH/RUNPATH en $f" >&2; fail=1
  fi
  if printf '%s\n' "$dyn" | grep -qE 'Shared library: \[(libc\.so\.6|libstdc\+\+\.so|libgcc_s\.so|libomp\.so|libgfortran\.so\.[0-9]|libgomp\.so\.[0-9]|libquadmath)'; then
    echo "ERROR dependencia prohibida en $f:" >&2
    printf '%s\n' "$dyn" | grep NEEDED >&2
    fail=1
  fi
  soname="$(printf '%s\n' "$dyn" | sed -n 's/.*Library soname: \[\(.*\)\].*/\1/p' | head -n 1)"
  if [[ -n "$soname" && "$soname" =~ \.so\.[0-9] ]]; then
    echo "ERROR SONAME versionado ($soname) en $f" >&2; fail=1
  fi
  if printf '%s\n' "$dyn" | grep -E 'Shared library: \[.*\.so\.[0-9]' >/dev/null; then
    echo "ERROR NEEDED versionado en $f:" >&2
    printf '%s\n' "$dyn" | grep NEEDED >&2
    fail=1
  fi
  if "$bin/llvm-nm" -D --undefined-only "$f" 2>/dev/null | grep -E ' U _ZGV' >/dev/null; then
    echo "ERROR símbolo glibc libmvec (_ZGV*) no soportado en Android Bionic en $f:" >&2
    "$bin/llvm-nm" -D --undefined-only "$f" 2>/dev/null | grep -E ' U _ZGV' >&2
    fail=1
  fi
done
if (( fail != 0 )); then exit 1; fi
echo "OK ELF ($abi): $# archivo(s) verificados"
