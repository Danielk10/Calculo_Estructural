#!/bin/bash
# run_calculix_tests.sh
#
# Compara CalculiX con 1 hilo y con todos los nucleos disponibles.
# OMP_NUM_THREADS controla las regiones OpenMP y, si no se define
# CCX_NPROC_EQUATION_SOLVER, tambien el solver SPOOLES MT.
# CCX_NPROC_EQUATION_SOLVER tiene prioridad para SPOOLES; se fija al
# mismo valor para que ambos usen todos los nucleos.
# OPENBLAS_NUM_THREADS se fija explicitamente para que OpenBLAS no dependa
# del valor de OMP_NUM_THREADS como respaldo.

set -euo pipefail

cd "$HOME"

FAKE_USR="${FAKE_USR:-${DESTDIR:-$HOME/fake_root}/data/data/com.diamon.civil/files/usr}"
CCX="${CCX:-$FAKE_USR/bin/ccx}"
export PATH="$FAKE_USR/bin:$HOME/.local/bin:$PATH"

[ -x "$CCX" ] || {
  echo "ERROR: no se encontro ccx en $CCX." >&2
  echo "Compila CalculiX con build_calculix_custom.sh o define CCX." >&2
  exit 1
}
[ -f test_calculix.inp ] || {
  echo "ERROR: falta test_calculix.inp en $HOME." >&2
  exit 1
}

NPROC="$(nproc)"
echo "Nucleos detectados por nproc: $NPROC"
echo "Ejecutable: $CCX"

echo "================================================="
echo "  Ejecutando Prueba SECUENCIAL (1 Nucleo)"
echo "================================================="
export OMP_NUM_THREADS=1
export OPENBLAS_NUM_THREADS=1
export CCX_NPROC_EQUATION_SOLVER=1
rm -f spooles.out
time "$CCX" -i test_calculix
if [ -s spooles.out ]; then
  grep -E "Using .* threads" spooles.out || true
else
  echo "spooles.out vacio: se uso el solver SPOOLES de 1 hilo."
fi

echo ""
echo "================================================="
echo "  Ejecutando Prueba PARALELA ($NPROC Nucleos)"
echo "================================================="
export OMP_NUM_THREADS="$NPROC"
export OPENBLAS_NUM_THREADS="$NPROC"
export CCX_NPROC_EQUATION_SOLVER="$NPROC"
rm -f spooles.out
time "$CCX" -i test_calculix
if [ -s spooles.out ]; then
  grep -E "Using .* threads" spooles.out || true
else
  echo "ADVERTENCIA: spooles.out vacio; no se uso el solver multihilo."
fi
