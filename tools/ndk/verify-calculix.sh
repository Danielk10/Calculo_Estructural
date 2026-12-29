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

python3 - "$tmp/portal_t1.dat" "$tmp/portal_t4.dat" <<'PY'
import sys

def parse_disps(path):
    rows = {}
    for line in open(path):
        parts = line.split()
        if len(parts) == 4 and parts[0].isdigit():
            rows[int(parts[0])] = [float(x) for x in parts[1:]]
    return rows

d1, d4 = parse_disps(sys.argv[1]), parse_disps(sys.argv[2])
assert d1 and set(d1) == set(d4), f"Nodos distintos: {d1.keys()} vs {d4.keys()}"
max_diff = max(abs(a - b) for k in d1 for a, b in zip(d1[k], d4[k]))
print(f"CalculiX 1 vs 4 threads max_abs_diff = {max_diff:.3e} (node3={d4[3]})")
assert max_diff < 1e-12, f"Diferencia 1 vs 4 hilos excesiva: {max_diff}"
PY
echo "=== [$abi] CALCULIX 2.24 (1 y 4 hilos) VERIFICADO OK ==="
