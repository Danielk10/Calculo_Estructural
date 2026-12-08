#!/bin/bash
# ==============================================================================
# Script de Preparación y Configuración de OpenSees y OpenSeesPy
# Entorno aislado con Python 3.11 para Validación Estructural Independiente
# ==============================================================================

set -euo pipefail

INSTALL_DEPS="${INSTALL_DEPS:-0}"

echo "=========================================================="
echo "🏗️  PREPARANDO ENTORNO AISLADO DE OPENSEES (PYTHON 3.11)"
echo "=========================================================="

# 1. Verificar dependencias del sistema. Solo se instalan con INSTALL_DEPS=1.
echo "📦 Paso 1: Verificando dependencias base del sistema..."
if ! command -v python3.11 >/dev/null 2>&1; then
    if [ "$INSTALL_DEPS" != "1" ]; then
        echo "ERROR: falta python3.11. Instalalo manualmente o ejecuta INSTALL_DEPS=1 $0" >&2
        exit 1
    fi
    echo "Instalando Python 3.11 vía PPA deadsnakes..."
    sudo add-apt-repository -y ppa:deadsnakes/ppa
    sudo apt-get update
    sudo apt-get install -y python3.11 python3.11-venv python3.11-dev
fi

if [ "$INSTALL_DEPS" = "1" ]; then
    sudo apt-get install -y liblapack-dev libopenmpi-dev tcl-dev tk-dev libeigen3-dev >/dev/null 2>&1 || true
else
    echo "Modo solo comprobacion: no se instalan paquetes del sistema."
fi

# 2. Configurar entorno virtual aislado en ~/opensees-env
ENV_DIR="$HOME/opensees-env"
echo "🐍 Paso 2: Configurando entorno virtual en $ENV_DIR..."

if [ ! -d "$ENV_DIR" ] || [ ! -x "$ENV_DIR/bin/python" ]; then
    if [ "$INSTALL_DEPS" != "1" ]; then
        echo "ERROR: falta el entorno $ENV_DIR." >&2
        echo "Ejecuta INSTALL_DEPS=1 $0 para crearlo e instalar OpenSeesPy." >&2
        exit 1
    fi
    python3.11 -m venv --clear "$ENV_DIR"
fi

# Activar entorno e instalar paquetes solo con autorizacion explicita.
source "$ENV_DIR/bin/activate"
if [ "$INSTALL_DEPS" = "1" ]; then
    pip install --upgrade pip >/dev/null 2>&1
    pip install openseespy numpy scipy matplotlib >/dev/null 2>&1
else
    echo "Modo solo comprobacion: no se instalan paquetes Python."
fi

# 3. Test de verificación
echo "🧪 Paso 3: Verificando instalación de OpenSeesPy..."
if ! python -c "import openseespy.opensees as ops; ops.wipe(); ops.model('basic', '-ndm', 2, '-ndf', 2); print('✅ OpenSeesPy inicializado correctamente')"; then
    echo "ERROR: OpenSeesPy no esta disponible en $ENV_DIR." >&2
    echo "Ejecuta INSTALL_DEPS=1 $0 para instalar las dependencias." >&2
    exit 1
fi

echo "=========================================================="
echo "🎉 ¡OpenSees y OpenSeesPy configurados exitosamente!"
echo ""
echo "Para activar el entorno y ejecutar análisis de validación:"
echo "  source ~/opensees-env/bin/activate"
echo "  python validate_with_opensees.py"
echo "=========================================================="
