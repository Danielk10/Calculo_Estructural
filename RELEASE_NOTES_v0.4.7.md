# Version Alfa 0.4.7 (versionCode 12)

Fecha: 10 de diciembre de 2026

Esta versión alfa (`v0.4.7`, código de versión `12`) actualiza el ecosistema nativo ARM64-v8a a **CalculiX 2.24** y **OpenBLAS 0.3.34 release**, mantiene el paralelismo multihilo con hasta **8 núcleos** y sincroniza las cabeceras del proyecto. Incluye además los cambios de interfaz y anuncios preparados en la versión 0.4.5. Incluye además la corrección del fallo de Gmsh al generar mallas tras la actualización de OpenBLAS.

---

## 🛠️ Mejoras y Cambios

### Motor nativo y álgebra lineal

• **CalculiX 2.24 (`libccx.so`):**
  • Nuevo binario `ccx` 2.24 para el solucionador FEA estructural y volumétrico.
  • Se mantiene OpenMP con **GNU `libgomp`** y la coherencia con el runtime de Fortran.
  • Dependencias de runtime reducidas a `libopenblas.so` y librerías del sistema.

• **OpenBLAS 0.3.34 release:**
  • Actualizados `libopenblas.so`, `libopenblas_v0.so` y `libopenblasp-r0.3.34.so`.
  • Compilada con **`MAX_THREADS=8`**: en un teléfono de 8 núcleos usa 8 hilos y en uno de 4 usa 4. Ya no queda limitada a 4 hilos como la build anterior.
  • Eliminadas las variantes obsoletas `libopenblasp-r0.3.33.dev.so` y `libopenblasp-r0.3.34.dev.so`.

• **Cabeceras OpenBLAS / ARPACK:**
  • Sincronizadas `cblas.h`, `f77blas.h`, `lapack.h`, `lapacke.h` y `openblas_config.h`.
  • Añadida `arpack/arpackicb.h`; el resto de cabeceras ARPACK ya coincidía.

• **Limpieza y seguridad de los binarios:**
  • Eliminado `RPATH`/`RUNPATH` de los cuatro binarios Android.
  • Segmentos `LOAD` alineados a **16 KB** (`0x4000`).
  • Enlaces de `AssetHelper` actualizados a `libopenblasp-r0.3.34.so`; los enlaces `.dev` antiguos se eliminan al preparar el runtime.

• **Cadena de compilación:**
  • `build_openblas_custom.sh` garantiza `MAX_THREADS>=8` aunque el equipo de compilación tenga menos núcleos.
  • OpenBLAS detecta en tiempo de ejecución los núcleos disponibles del teléfono, hasta el máximo configurado.

### Interfaz y anuncios (cambios de 0.4.5)

• **Anuncio nativo de AdMob** en Cálculo Estructural y Sólidos 3D, con reintentos automáticos y espera al consentimiento UMP.
• **Banner adaptable** sin fondo blanco en modo oscuro y recálculo al girar la pantalla.
• **Modo inmersivo** con ocultación de las barras del sistema y restauración al recuperar el foco.
• **Barra superior** con la altura correcta y sin la franja vacía sobre el título.

---

## ✅ Validación

• `libccx.so` reporta `Version 2.24`.
• `openblas_get_config()` reporta `MAX_THREADS=8`; en el equipo de prueba (4 núcleos) usa 4 hilos y respeta el máximo configurado.
• `readelf -d` no muestra `RPATH`/`RUNPATH` y los segmentos `LOAD` están alineados a `0x4000`.
• Gmsh genera malla correctamente tras la actualización de OpenBLAS (símbolos `__muldc3`/`__mulsc3` resueltos).
• APK y AAB de producción compilados y firmados para este lanzamiento.


---

## 🐞 Corrección (0.4.7)

• **Gmsh fallaba al generar la malla** con `CANNOT LINK EXECUTABLE ... cannot locate symbol "__muldc3"` tras actualizar OpenBLAS a 0.3.34.

• Causa: `libgmsh.so` referencia `__muldc3` y `__mulsc3` (soporte de complejos de compiler-rt) sin enlazarlos. En 0.4.4 se resolvían porque la OpenBLAS anterior los exportaba; la 0.3.34 ya no los aporta.

• Solución: shim `libgmsh_complex_shim.so` con las implementaciones de compiler-rt, cargado por `LD_PRELOAD` en todos los lanzadores de Gmsh. El script de compilación de Gmsh ahora enlaza compiler-rt y aborta si esos símbolos quedan sin resolver.

---

## 🔗 Enlaces

• Términos del Servicio: https://todoandroid.42web.io/terminos-servicio-calculo-estructural.html
• Política de privacidad: https://todoandroid.42web.io/politica_privacidad_structural_analysis_fea_3d.html

---

## 📜 Licencia

Cálculo Estructural se distribuye bajo GNU GPL v3.0 por integrar CalculiX 2.24. El código fuente está disponible en este repositorio.
