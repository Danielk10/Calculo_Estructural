#!/data/data/com.termux/files/usr/bin/bash
# preparar_calculix.sh
#
# Comprueba el entorno de ejecucion de CalculiX. Por defecto NO instala nada.
# En Termux usa el ccx construido en fake_root; en un host Debian/Ubuntu se
# pueden instalar dependencias solo con INSTALL_DEPS=1 de forma explicita.

set -euo pipefail

FAKE_USR="${FAKE_USR:-${DESTDIR:-$HOME/fake_root}/data/data/com.diamon.civil/files/usr}"
CCX="${CCX:-$FAKE_USR/bin/ccx}"

echo "==============================================="
echo "Verificando CalculiX y sus dependencias..."
echo "==============================================="

if [ -x "$CCX" ]; then
  echo "OK: ejecutable $CCX"
  "$CCX" -v 2>&1 | sed -n '1,4p' || true
else
  echo "AVISO: no se encontro $CCX. Compila CalculiX con build_calculix_custom.sh."
fi

if [ "${INSTALL_DEPS:-0}" = "1" ]; then
  if command -v apt-get >/dev/null 2>&1; then
    echo "Instalando dependencias de CalculiX (INSTALL_DEPS=1)..."
    sudo apt-get update
    sudo apt-get install -y liblapack3 libarpack2t64 libgfortran5 libgomp1 2>/dev/null \
      || sudo apt-get install -y liblapack3 libarpack2 libgfortran5 libgomp1
  else
    echo "AVISO: apt-get no esta disponible; no se instala nada."
  fi
else
  echo "Modo solo comprobacion: no se instala nada."
  echo "Para instalar dependencias en un host Debian/Ubuntu: INSTALL_DEPS=1 $0"
fi

echo "==============================================="
echo "Pruebas de rendimiento:"
echo "  bash ~/run_calculix_tests.sh"
echo ""
echo "Ejecutar un modelo con todos los nucleos:"
echo "  export OMP_NUM_THREADS=\"\$(nproc)\""
echo "  export OPENBLAS_NUM_THREADS=\"\$(nproc)\""
echo "  export CCX_NPROC_EQUATION_SOLVER=\"\$(nproc)\""
echo "  ccx <nombre_archivo_sin_extension>"
echo ""
echo "Modo secuencial (1 nucleo):"
echo "  export OMP_NUM_THREADS=1"
echo "  export OPENBLAS_NUM_THREADS=1"
echo "  export CCX_NPROC_EQUATION_SOLVER=1"
echo "==============================================="
