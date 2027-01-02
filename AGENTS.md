# Structural Analysis FEA 3D (CalculiX — `com.diamon.civil`)

- Compilar 100 % desde fuentes fijadas en `tools/ndk/sources.lock` con Android NDK r30 (`30.0.16248370`), API 24 a 37, páginas de 16 KiB, Gradle `9.9.1`, AGP `9.5.1`, JDK 21 y cero dependencias de Termux ni X11/Tk.
- Soportar las cinco ABI (`arm64-v8a`, `x86_64`, `armeabi-v7a`, `x86` desde API 24; `riscv64` experimental desde API 37). Nunca duplicar un binario de otra ABI.
- Usar GNU Fortran 16.2.0 con OpenMP y una sola biblioteca `libgomp.so` + `libgfortran.so` (cero `libomp.so`), manteniendo alineación `PT_LOAD >= 16384`, SONAME sin versión, sin `RPATH/RUNPATH`, sin `_ZGV*` y cero ELFs en `assets/`.
- **OCCT `8.0.2` completo + `VTK 9.7.2` (compartido en `ndk30-base-v2`):**
  - `FreeType 2.13.3` + `FreeImage 3.18.0` + `RapidJSON 1.1.0` + `Draco 1.5.9` (`libTKDEGLTF.so`, `libTKXSDRAWGLTF.so`) + `oneTBB 2023.2.0` + `GLES2/EGL` + `DRAWEXE -b` headless (`-DBUILD_MODULE_Draw=ON -DUSE_TK=OFF` sobre `libtcl8.6.19`, cero Tk/X11) + `VTK 9.7.2` (GLES/EGL sin X11) enlazado con OCCT (`-DUSE_VTK=ON` → `libTKIVtk.so` + `libTKIVtkDraw.so`).
  - Conservar en `tools/ndk/patches/occt-android-draw.patch`: (1) `DRAW` headless sin Tk/X11, (2) alineación a `alignof(std::max_align_t)` en `NCollection_IncAllocator.cxx` (corrige `SIGBUS`/`BUS_ADRALN` en `armeabi-v7a`), (3) cierre `fclose(myFILE)` en `OSD_File::Close()` (corrige el aborto `fdsan` código 134 en Android 11+ sin necesitar `LD_PRELOAD=libfdsan_bypass.so`), y (4) uso de `TMPDIR` en `OSD_File::BuildTemporary()` y `Draw_Interpretor::SetDoLog()`. Exportar `CSF_OCCTResourcePath`, `DRAWHOME` y `DRAWDEFAULT` junto a `CASROOT`.
- **Distribución (OCCT completo + VTK en todas las variantes):**
  - **GitHub Releases:** 5 APK separados por ABI **con OCCT `8.0.2` completo + `VTK 9.7.2` + `libTKIVtk.so` + `libTKIVtkDraw.so`** (nunca AAB ni paquetes multi-ABI).
  - **Google Play:** 1 AAB de 4 ABI (`arm64-v8a`, `armeabi-v7a`, `x86`, `x86_64`) **también con OCCT `8.0.2` completo + `VTK 9.7.2` + `libTKIVtk.so` + `libTKIVtkDraw.so`**, `FreeType`, `FreeImage`, `RapidJSON`, `Draco`, `oneTBB`, `GLES2/EGL`, `DRAWEXE -b`, `Gmsh 5.0.0`, `CalculiX 2.24` y `SceneView` (verificando que la descarga comprimida por ABI quede por debajo del límite de 200 MB de Google Play).
- **Caché privada (`Danielk10/cae-android-ndk-cache`):**
  - Restaurar base actual con `tools/ndk/cache.sh restore-all` (`ndk30-base-v1`, conservar como respaldo hasta que el dueño autorice borrarlo).
  - Al validar el OCCT completo + VTK en las 5 ABI, subir la nueva base común a **`CAE_CACHE_TAG=ndk30-base-v2`** y el overlay de CalculiX (`ccx`, `SPOOLES`, `ARPACK`) a **`ndk30-calculix-v1`** (`cache.sh save-overlay calculix <abi>`), y sincronizar las fórmulas en los 3 repositorios.
- Trabajar directamente en `main` (el respaldo previo queda en `respaldo-pre-ndk-5abi-20261228`). Nunca publicar en GitHub Releases ni Google Play sin aprobación explícita del dueño; no subir claves de firma, APK ni AAB a Git.
