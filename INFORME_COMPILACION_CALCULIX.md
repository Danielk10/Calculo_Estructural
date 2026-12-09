# Informe de compilación de CalculiX 2.24 en Termux/Android

Este informe resume el proceso automatizado de compilación de CalculiX 2.24 para
un entorno Android/Termux, con instalación final en `fake_root`. El proceso
asegura compatibilidad con sistemas modernos (AArch64, alineación de 16 KB)
mediante el uso de flags específicos (`-pie`, `-Wl,-z,max-page-size=16384`,
`-ffile-prefix-map`).

## Dependencias

Todas las dependencias se compilan e instalan en el prefijo `$FAKE_USR` para
asegurar la integridad del árbol de instalación.

### 1. SPOOLES 2.2
- **Proceso:** Descarga, verificación SHA-256, aplicación del parche oficial de
  CalculiX 2.24, configuración de `Make.inc` (usando `-Oz`, `-fPIC`, `-fPIE`),
  compilación de la librería base (`make lib`) y de la variante multihilo
  (`MT/src`).
- **Instalación:** Cabeceras en `$FAKE_USR/include/spooles` y librerías
  (`libspooles.a`, `libspoolesMT.a`) en `$FAKE_USR/lib`.

### 2. OpenBLAS
- **Proceso:** Compilación con soporte LAPACK (`NOFORTRAN=0`), optimización
  ARMv8, multihilo (`USE_THREAD=1`) y alineación de 16 KB en el enlazador.
- **Instalación:** Instalada como biblioteca compartida (`libopenblas.so`) en
  `$FAKE_USR/lib`.

### 3. ARPACK-NG
- **Proceso:** Configuración vía CMake enlazando contra `libopenblas.so`,
  deshabilitando ejemplos y pruebas.
- **Instalación:** Instalada como librería estática (`libarpack.a`) en
  `$FAKE_USR/lib`.

## Verificación de las fuentes

- `ccx_2.24.src.tar.bz2`: SHA-256
  `99fb4f9b0ec19b100a914c3a097ea1e7f0c22f715b96338acc4a66b63306a2e2`.
- `ccx_2.24.SPOOLEScorrection.tar.bz2`: SHA-256
  `be2ab25972ae95264ff6ab7fd16d7122179cfb867dc373f41bb1d63b98688b00`.
- `spooles.2.2.tgz`: SHA-256
  `a84559a0e987a1e423055ef4fdf3035d55b65bbe4bf915efaa1a35bef7f8c5dd`.

Los tres hashes se comprueban antes de extraer; si cambian, el script aborta.

## Parches y Correcciones en CalculiX (Aplicados en build_calculix_custom.sh)

Para lograr una compilación exitosa en el entorno Termux, se aplican los
siguientes ajustes automáticos:

1. **OpenMP (`omp_lib`):** Reemplazo de `use omp_lib` por
   `include "omp_lib.h"`, generación del header con las declaraciones
   necesarias y reordenación del include detrás de `implicit none` cuando
   corresponde (`mafillprhs.f`, `mafillv1rhs.f`, `mafillv2rhs.f`).
2. **`matvec_struct.f`:** Eliminación de `IMPLICIT NONE` para evitar conflictos
   con declaraciones de atributos.
3. **`readnewmesh.c`:** **No requiere parche en 2.24.** `readnewmesh()` ya
   termina con `return;`; el único `return NULL;` pertenece a `genratiomt()`,
   que devuelve `void *` y debe conservarlo. Sustituirlo por `return;` rompería
   la compilación y el callback de multithreading.

## Proceso de Compilación de CalculiX

El proceso automatizado genera un `Makefile_android` personalizado:

- **Flags clave:** `-fopenmp=libgomp`, `-pthread`,
  `-ffile-prefix-map=$DESTDIR=`, `-pie`,
  `-Wl,-z,max-page-size=16384`.
- **Enlazado:** Se utiliza `gfortran` (`FC`) como enlazador final para resolver
  dependencias de Fortran, incluyendo `-lopenblas` y las librerías estáticas de
  SPOOLES y ARPACK. No se enlaza `-lomp`: `gfortran -fopenmp` aporta `libgomp`
  y así todo el ejecutable usa un único runtime OpenMP.
- **`buildinfo.o`:** Se compila y enlaza aparte porque `buildinfo.c` no forma
  parte de `SCCXC` y guarda la fecha de compilación. El Makefile oficial de
  2.24 lo requiere para el objetivo `ccx_2.24.a`.

El binario resultante (`ccx`) se instala en `$FAKE_USR/bin/ccx` y se verifica
con `readelf` (16 KB) y `ccx -v`.
