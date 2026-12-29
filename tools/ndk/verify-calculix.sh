#!/usr/bin/env bash
# Validación real bajo Android QEMU de CalculiX 2.24 (ccx) con 1 y 4 hilos OpenMP/SPOOLES MT
# usando el modelo portal_frame_2d.inp + auditoría ELF 16 KiB (cero libomp.so).
source "$(dirname "$0")/android.sh" "$@"

ccx_bin="$prefix/bin/ccx"
test -x "$ccx_bin" || { echo "Falta $ccx_bin" >&2; exit 1; }
bash "$tools_dir/check-elf.sh" "$abi" "$ccx_bin"
"$READELF" -d "$ccx_bin" | grep -q 'libomp\.so' && { echo "ERROR: ccx enlaza libomp.so" >&2; exit 1; } || true
"$READELF" -d "$ccx_bin" | grep -q 'libgomp\.so' || { echo "ERROR: ccx no enlaza libgomp.so" >&2; exit 1; }

case "$abi" in
  riscv64)
    echo "[$abi] Auditoría estática ELF de CalculiX 2.24 ccx OK (sin system.img QEMU oficial)."
    exit 0
    ;;
esac

tmp="$(mktemp -d "$work/verify-ccx-$abi-XXXXXX")"
trap 'rm -rf "$tmp"' EXIT

repo_root="$(cd "$tools_dir/../.." && pwd)"
cp "$repo_root/sample_models/portal_frame_2d.inp" "$tmp/portal.inp"

for t in 1 4; do
  echo "=== [$abi] CalculiX 2.24 ccx (OMP_NUM_THREADS=$t, CCX_NPROC_EQUATION_SOLVER=$t) ==="
  rm -f "$tmp/portal.dat" "$tmp/portal.frd" "$tmp/spooles.out"
  (
    cd "$tmp"
    env OMP_NUM_THREADS="$t" OPENBLAS_NUM_THREADS=1 CCX_NPROC_EQUATION_SOLVER="$t" \
      bash "$tools_dir/run-android.sh" "$abi" "$ccx_bin" -i portal 2>&1 | tee "$tmp/ccx_t${t}.out"
  )
  grep -F "Job finished" "$tmp/ccx_t${t}.out" >/dev/null
  test -s "$tmp/portal.dat"
  test -s "$tmp/portal.frd"
  cp "$tmp/portal.dat" "$tmp/portal_t${t}.dat"
done

diff -u "$tmp/portal_t1.dat" "$tmp/portal_t4.dat"
echo "=== [$abi] CALCULIX 2.24 (1 y 4 hilos bit-a-bit) VERIFICADO OK ==="
