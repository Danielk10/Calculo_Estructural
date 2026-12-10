# Structural Analysis FEA 3D

[![Release](https://img.shields.io/badge/Release-v0.4.6-brightgreen.svg)](https://github.com/Danielk10/Calculo_Estructural/releases/tag/v0.4.6)
[![Android](https://img.shields.io/badge/Android-7.0%2B%20(API%2024--37)-3DDC84?logo=android&logoColor=white)](https://developer.android.com)
[![Architecture](https://img.shields.io/badge/Architecture-ARM64--v8a%20(329%20Binaries)-blue?logo=arm&logoColor=white)](https://developer.android.com/ndk)
[![CalculiX](https://img.shields.io/badge/CalculiX%20build-v2.24%20MT-darkgreen)](https://www.calculix.de)
[![OpenCASCADE](https://img.shields.io/badge/OpenCASCADE%20build-v8.0.0.p1%20glTF-orange)](https://www.opencascade.com)
[![Gmsh](https://img.shields.io/badge/Gmsh%20build-v5.0.0-red)](https://gmsh.info)
[![oneTBB](https://img.shields.io/badge/oneTBB%20build-v2021.13.0-blue)](https://github.com/uxlfoundation/oneTBB)
[![Draco](https://img.shields.io/badge/Google%20Draco%20build-v1.5.7-green)](https://github.com/google/draco)
[![HDF5](https://img.shields.io/badge/HDF5%20build-v2.3.0-purple)](https://www.hdfgroup.org)
[![VTK](https://img.shields.io/badge/VTK%20build-v9.7.2-lightgrey)](https://vtk.org)
[![License: GPL v3](https://img.shields.io/badge/License-GPLv3-blue.svg)](https://www.gnu.org/licenses/gpl-3.0)
[![Gradle](https://img.shields.io/badge/Gradle-9.6.0-02303A?logo=gradle&logoColor=white)](https://gradle.org)
[![AGP](https://img.shields.io/badge/AGP-9.5.1-green)](https://developer.android.com/build)

**Structural Analysis FEA 3D** (`com.diamon.civil`) es una plataforma profesional de cálculo estructural y análisis por elementos finitos (FEA 3D) para Android. Integra de forma nativa los motores computacionales industriales **CalculiX**, **OpenCASCADE Technology (OCCT)** y **Gmsh** a través del **Android NDK (ARM64-v8a)** con enlaces de alto rendimiento en **Java, Kotlin y C++ (JNI)**.

> **Estado de la cadena nativa (diciembre de 2026).**
> La versión **v0.4.6** integra **CalculiX 2.24** y **OpenBLAS 0.3.34**
> (hasta 8 hilos). Los scripts de compilación están fijados a **OCCT 8.0.2**,
> **Gmsh 4.15.2**, **HDF5 1.14.6**, **MED 6.0.1**, **oneTBB 2023.2.0**,
> **Draco 1.5.9** y **VTK 9.7.2**; esas versiones se aplicarán en una próxima
> recompilación. El lanzamiento de GitHub **v0.4.6** se publica por ahora sin
> APK ni AAB; los artefactos se añadirán al completar la compilación y la validación.

---

## 📜 Declaración de Licencia y Cumplimiento GPL v3.0

### Proyecto basado en CalculiX - Cumplimiento Copyleft GPL
Este repositorio contiene el código Android de la aplicación y los scripts que
construyen el núcleo de **CalculiX** como solucionador por elementos finitos
(FEA). La versión v0.4.6 integra **CalculiX 2.24** y la cadena de scripts
compila esa misma versión. Todo el proyecto conjunto está licenciado bajo
**GNU General Public License v3.0 (GPLv3)** para cumplir estrictamente con las
obligaciones copyleft de CalculiX.

Este proyecto se publica en **GitHub** y **Google Play Store**. La aplicación es **completamente gratuita**, sin compras internas ni suscripciones, y se financia únicamente con **anuncios de Google AdMob**.

---

### ⚠️ Declaración Formal de Cumplimiento con la Licencia GPL de CalculiX

Se declara explícitamente que:

1. **CalculiX está distribuido bajo GNU General Public License (GPL)**. La
   versión incluida en v0.4.6 es **2.24**, compilada con la cadena de scripts
   de este repositorio.
2. El ejecutable y librerías nativas de v0.4.6 se compilan con el NDK r30 y la
   cadena de scripts reproducible incluida en el repositorio.
3. **Copyright:** Guido Dhondt, 1998-2026.
4. Todo el proyecto conjunto se licencia bajo **GNU GPL v3.0**.
5. **Se publican versiones y APKs en GitHub y Google Play** (con monetización únicamente por anuncios).
6. **Se cumplen todas las obligaciones de distribución GPL**:
   - ✅ Incluir el **texto completo de la licencia GPL v3.0**.
   - ✅ Incluir los **avisos de copyright de CalculiX 2.24**.
   - ✅ **Proporcionar el código fuente completo** del proyecto conjunto a cualquier usuario.
   - ✅ Permitir que los usuarios **modifiquen, estudien y redistribuyan** el proyecto bajo GPL.
   - ✅ No aplicar restricciones adicionales que violen las libertades de la GPL.

*Fundamento legal GPL:*
- La GPL **permite el uso comercial, venta y monetización**.
- La GPL **permite la redistribución** de binarios y paquetes (.apk, .aab) siempre que el código fuente esté disponible.
- La GPL **no prohíbe los anuncios**, exigiendo la disponibilidad del código fuente y la preservación de las 4 libertades del software libre.

**Fuente oficial de CalculiX:** [https://www.calculix.de](https://www.calculix.de)

---

## 📄 Licencias de los Componentes y Dependencias de Ingeniería

El proyecto integra las siguientes librerías científicas de código abierto:

| Componente / Librería | Versión incluida (v0.4.6) | Propósito en la Aplicación | Licencia | Página Oficial |
| :--- | :--- | :--- | :--- | :--- |
| **CalculiX (CCX)** | **2.24** | Motor físico y solucionador FEA estructural/volumétrico | **GNU GPL v2.0+** | [https://www.calculix.de](https://www.calculix.de) |
| **OpenCASCADE (OCCT)** | **8.0.0.p1** | Núcleo CAD 3D, operaciones BRep, STEP/IGES, glTF y DRAWEXE | **GNU LGPL v2.1** | [https://www.opencascade.com](https://www.opencascade.com) |
| **Gmsh** | **5.0.0 (etiqueta/API de la app)** | Generador de mallas 3D (C3D10, C3D8, C3D4, etc.) | **GNU GPL v2.0+** | [https://gmsh.info](https://gmsh.info) |
| **SPOOLES** | **2.2 MT** | Solución matricial dispersa multihilo (Multi-Threaded) | **Dominio Público** | [https://netlib.org/linalg/spooles/spooles.2.2.html](https://netlib.org/linalg/spooles/spooles.2.2.html) |
| **ARPACK** | **arpack-ng** | Solucionador de autovalores y frecuencias modales | **Permisiva (BSD-like)** | [https://github.com/opencollab/arpack-ng](https://github.com/opencollab/arpack-ng) |
| **OpenBLAS / LAPACK** | **0.3.34** (MAX_THREADS=8) | Álgebra lineal optimizada multihilo para ARM64; usa los núcleos disponibles hasta 8 | **BSD 3-Clause** | [https://www.openblas.net](https://www.openblas.net) |
| **BLAS (Netlib)** | - | Álgebra lineal básica | **Reference BLAS** | [https://www.netlib.org/blas/](https://www.netlib.org/blas/) |
| **oneAPI TBB (oneTBB)** | **2021.13.0** | Planificador de tareas y paralelismo para OpenCASCADE (`libtbb`, `libtbbmalloc`) | **Apache 2.0** | [https://github.com/uxlfoundation/oneTBB](https://github.com/uxlfoundation/oneTBB) |
| **Google Draco** | **1.5.7** | Compresión y descompresión ultrarrápida de mallas 3D | **Apache 2.0** | [https://github.com/google/draco](https://github.com/google/draco) |
| **HDF5 (C, C++, Fortran, Tools)** | **2.3.0** | Almacenamiento jerárquico de matrices y datos científicos masivos | **BSD-style** | [https://www.hdfgroup.org](https://www.hdfgroup.org) |
| **MEDfile (MED-fichier)** | **6.0.1** | Formato estándar de intercambio de mallas y campos FEA (port CMake Salome) | **GNU LGPL v3.0** | [https://github.com/chennes/med](https://github.com/chennes/med) |
| **SZIP / libsz** | **2.1.1** | Algoritmo de compresión científica sin pérdidas para HDF5 | **BSD-like** | [https://www.hdfgroup.org](https://www.hdfgroup.org) |
| **libaec** | **1.0.6** | Codificación de entropía adaptativa (Adaptive Entropy Coding) | **BSD 2-Clause** | [https://gitlab.dkrz.de/k202009/libaec](https://gitlab.dkrz.de/k202009/libaec) |
| **Tcl / Tk** | **8.6** | Intérprete y entorno de scripting para DRAWEXE | **BSD-like** | [https://www.tcl.tk](https://www.tcl.tk) |
| **FreeType / FreeImage** | - | Renderizado de fuentes y texturas CAD | **FTL / GPL / FIPL** | [https://freetype.org](https://freetype.org) |
| **RapidJSON** | **1.1.0** | Serialización y deserialización JSON de alto rendimiento | **MIT** | [https://rapidjson.org](https://rapidjson.org) |
| **SceneView / Filament** | **4.18.0** | Visor 3D PBR/Unlit con control táctil interactivo | **Apache 2.0** | [https://github.com/SceneView/sceneview-android](https://github.com/SceneView/sceneview-android) |
| **iText 7 Core** | **7.2.5** | Generación de memorias de cálculo en PDF | **AGPL v3.0 / Commercial** | [https://itextpdf.com](https://itextpdf.com) |
| **Código Android** | **v0.4.6** | Aplicación Android (Java, Kotlin, C++ JNI) | **GNU GPL v3.0** | [https://www.gnu.org/licenses/gpl-3.0.en.html](https://www.gnu.org/licenses/gpl-3.0.en.html) |

> **Nota:** las versiones de la tabla corresponden a los binarios incluidos en
> v0.4.6. La cadena de scripts está fijada a otras versiones (tabla siguiente),
> que se aplicarán en una próxima recompilación.

### Versiones objetivo de la cadena de scripts

Estas son las versiones que descargan, verifican y compilan los scripts de este
repositorio. **CalculiX 2.24** y **OpenBLAS 0.3.34** ya están integrados en
v0.4.6; el resto de versiones se aplicará en una próxima compilación.

| Componente | Versión objetivo | Fijación |
| :--- | :--- | :--- |
| CalculiX (CCX) | **2.24** | SHA-256 del tar oficial |
| SPOOLES | **2.2 MT** | SHA-256 + corrección oficial de CalculiX 2.24 |
| ARPACK-NG | **3.9.1** | commit `40329031` |
| OpenBLAS | **0.3.34** | commit `e0166008` (LP64) |
| HDF5 | **1.14.6** | tag `hdf5_1.14.6`, commit `7bf34044` |
| libaec (SZIP) | **1.1.8** | tag `v1.1.8`, commit `f495d532` |
| MEDfile | **6.0.1** | tag `v6.0.1`, commit `2802c288` |
| oneTBB | **2023.2.0** | tag `v2023.2.0`, commit `41158a44` |
| Google Draco | **1.5.9** | commit `55462882` |
| RapidJSON | **1.1.0** | tag `v1.1.0`, commit `f54b0e47` |
| Tcl / Tk | **8.6.18** | tags `core-8-6-18` |
| OCCT | **8.0.2** | tag `V8_0_2` |
| Gmsh | **4.15.2** | tag `gmsh_4_15_2`, commit `657c8e91` |
| VTK | **9.7.2** | tag `v9.7.2`, commit `695092e2` |

---

## 🔒 Términos de Licencia GPL v3.0

Todo el proyecto (código de la aplicación + CalculiX) se distribuye bajo la licencia **GNU General Public License v3.0**. La versión v0.4.6 incluye CalculiX 2.24:

> **CalculiX comes with ABSOLUTELY NO WARRANTY. This is free software, and you are welcome to redistribute it under certain conditions, see gpl.htm**
>
> **GNU GENERAL PUBLIC LICENSE**  
> Version 3, 29 June 2007  
>
> **Libertades Fundamentales:**
> - ✅ Libertad de **ejecutar el programa** para cualquier propósito (académico, comercial o profesional).
> - ✅ Libertad de **estudiar y modificar** el código fuente.
> - ✅ Libertad de **redistribuir copias** (incluyendo paquetes APK y App Bundles).
> - ✅ Libertad de **distribuir versiones modificadas** bajo la misma licencia copyleft.
>
> **Obligaciones de Distribución:**
> - ⚠️ Suministrar el **código fuente completo** a los receptores del software.
> - ⚠️ Incluir el **texto íntegro de la licencia GPL v3.0** y los **avisos de copyright**.
> - ⚠️ Permitir a los usuarios **modificar y redistribuir** bajo la GPL.
> - ⚠️ No imponer **restricciones adicionales** que limiten las libertades de la GPL.

---

## 📌 Aviso de Copyright de CalculiX

El siguiente aviso corresponde al binario incluido en la **versión v0.4.6**
(CalculiX 2.24).

```
Copyright © Guido Dhondt, 1998-2026.
All rights reserved.

CalculiX Version 2.24 - Three-Dimensional Structural Finite Element Program
Developed by Guido Dhondt (MTU Munich)
Website: https://www.calculix.de

This program is free software; you can redistribute it and/or modify
it under the terms of the GNU General Public License as published by
the Free Software Foundation; see gpl.htm.
```

---

## 📌 Aclaraciones Técnicas y de Licencia

- **Todo el proyecto (código Android + CalculiX)** se licencia bajo **GNU GPL v3.0** para satisfacer las condiciones copyleft de CalculiX.
- **Se utiliza el código fuente oficial de CalculiX** ([calculix.de](https://www.calculix.de)): 2.24 en la versión v0.4.6 y en la cadena de scripts.
- **Se incluye el parche oficial de SPOOLES 2.2 MT de Netlib** con soporte multihilo OpenMP.
- **CalculiX usa GNU OpenMP (`libgomp`)** para C y Fortran; se evita mezclar `libgomp` y `libomp` en el mismo ejecutable.
- **Se incluye el parche de Android para OpenCASCADE (`DRAWEXE`)** evitando bloqueos de `fdsan` en Android 11+ mediante `libfdsan_bypass.so`.

---

## 🌟 Módulos y Capacidades del Sistema

### 1. 🏗️ Módulo de Cálculo Estructural (Pórticos, Vigas, Cerchas, Losas y Muros)
- **Motor de Cálculo Real Integrado:** **CalculiX (`ccx`)** resolviendo formulaciones de vigas elásticas Timoshenko (`B31`, `B32`), losas cáscara (`S4R`) y muros de cortante en tensión plana (`CPS4`). La versión v0.4.6 usa 2.24.
- **Lienzo Gráfico 2D Interactivo (`GridEditorView`):**
  - Trazado de nudos, barras y paneles con ajuste a cuadrícula (*Snap-to-Grid* a $0.5\text{ m}$).
  - Asignación rápida de apoyos: Empotrado (*Fixed*), Articulado (*Pinned*), Rodillo móvil (*Roller*) y Libre (*Free*).
  - Cargas puntuales nodales ($F_x, F_y, F_z$), momentos y cargas distribuidas ($w$).
- **12 Plantillas Predefinidas de Ingeniería:**
  1. *Pórtico Simple 2D (4x3m con carga lateral 10 kN).*
  2. *Pórtico Industrial de 2 Crujías (8x3m).*
  3. *Viga Continua Bi-tramo con apoyos múltiples.*
  4. *Cercha a Dos Aguas (Pitched Roof Truss con tirante L100x10).*
  5. *Viga con Voladizo.*
  6. *Edificio de 3 Pisos x 2 Crujías (Patrón sísmico triangular).*
  7. *Puente de Celosía Warren 12m (15 barras).*
  8. *Viga Continua de Concreto 25 MPa (4m + 3m + 2m).*
  9. *Cercha Pratt de 10m de luz.*
  10. *Ménsula en Voladizo.*
  11. *Losa Bidireccional de Concreto (S4R Shell 4x4m).*
  12. *Muro de Cortante de Concreto Armado (CPS4 Plane Stress).*
- **Diagramas de Acciones Internas y Deformadas:**
  - Deformada elástica 3D amplificable ($1\times$ a $1000\times$).
  - Diagrama de Momento Flector ($M_{33}$) con relleno cromático y detección exacta de puntos de inflexión (*Zero-Crossing*).
  - Diagrama de Fuerza Cortante ($V_{22}$) y Diagrama de Fuerza Axial ($N$).
  - Comprobación de derivas sísmicas de entrepiso según normativas internacionales (**NSR-10** $\le 1.0\%$ y **ASCE 7-22** $\le 1.5\%$).
- **Verificación Independiente:** Certificación y contrastación física de equilibrio estático y soluciones analíticas en todos los presets.

---

### 2. 🧊 Módulo de Sólidos 3D y Modelado CAD (OpenCASCADE & Gmsh)
- **Modelador Paramétrico CAD (OCCT):**
  - Primitivas volumétricas continuas: Bloque (`Box`), Cilindro (`Cylinder`), Esfera (`Sphere`).
  - Operaciones de modificación: Redondeos de aristas (`Fillet`), Achaflanado (`Chamfer`), Extrusión (`Extrude`).
  - Operaciones Booleanas BRep: Unión (`BRepAlgoAPI_Fuse`), Corte / Perforación (`BRepAlgoAPI_Cut`) e Intersección (`BRepAlgoAPI_Common`).
- **Importador CAD Universal:**
  - Compatibilidad completa con **STEP (`.step`, `.stp`)**, **IGES (`.iges`, `.igs`)**, **BREP (`.brep`)**, **STL (`.stl`)** y scripts de Gmsh **(`.geo`)**.
- **Generador de Mallas Tetraédricas Cuadráticas (Gmsh):**
  - Elementos de alto orden **`C3D10` (Tetraedro Cuadrático de 10 nodos)** sin bloqueo por cortante (*shear locking*).
  - Elementos estructurados `C3D8`/`C3D20` (Hexaedros) y `C3D6`/`C3D15` (Prismas).
- **Condiciones de Borde y Cargas en Superficies:**
  - Empotramientos en caras base ($X^-, X^+, Y^-, Y^+, Z^-, Z^+$).
  - Cargas distribuidas nodales equivalentes.
- **Resolución FEA y Renderizado SceneView:**
  - Cálculo de tensiones de Von Mises con CalculiX `ccx`.
  - Conversión a GLB unlit (`KHR_materials_unlit`) mediante `frd_converter` nativo C++.

---

### 3. 🖥️ Módulo Terminal Integrada para Ingeniería
- **Consola NDK Interactiva:**
  - Ejecución directa de binarios nativos: `DRAWEXE` (OpenCASCADE), `gmsh` (Mallador 3D) y `ccx` (CalculiX multihilo).
  - Comandos integrados de diagnóstico: `test-gmsh`, `test-draw`, `test-occt`, `ls`, `pwd`, `cat`.
  - Historial de comandos persistente y copia de registros al portapapeles con un toque.

---

### 4. 📄 Memorias de Cálculo en PDF y Visor 3D
- **Exportación de Reportes PDF:**
  - Memorias de cálculo completas generadas con iText 7 y Android PdfDocument.
  - Incluyen datos del proyecto, nudos, barras, materiales, propiedades de sección, reacciones basales, envolventes de solicitaciones internas, derivas de entrepiso y certificación de equilibrio estático.
  - Almacenamiento directo en la carpeta pública `Download/` compatible con Scoped Storage (Android 11 a 16+).

---

### 5. ⚡ Ecosistema Científico Nativo ARM64-v8a (oneTBB, Google Draco & Suite HDF5)
- **Paralelismo Multihilo con oneTBB (`libtbb.so`, `libtbbmalloc.so`):**
  - Motor de tareas concurrentes y asignador de memoria de alto desempeño que acelera los algoritmos de modelado B-Rep y operaciones booleanas pesadas de OpenCASCADE.
- **Compresión Geométrica 3D Ultrarrápida (Google Draco):**
  - Módulos nativos (`draco_decoder`, `draco_encoder`) para compactar y descomprimir mallas 3D complejas con reducciones superiores al 90%, garantizando máxima fluidez en el visor 3D interactivo para dispositivos móviles.
- **Almacenamiento Científico Jerárquico (HDF5 & MEDfile):**
  - Ecosistema completo para gestión de matrices de rigidez, historias temporales y grandes mallas de elementos finitos con compresión sin pérdidas vía SZIP (`libsz.so`) y codificación de entropía adaptativa (`libaec.so`).
  - Suite de utilidades de consola (`h5dump`, `h5ls`, `h5diff`, `h5repack`, `h5copy`, `h5stat`, `h5clear`) operables directamente desde la terminal interna.
- **Intercambio CAD Moderno (OpenCASCADE glTF):**
  - Módulos `TKDEGLTF` y `TKXSDRAWGLTF` integrados para exportación de modelos paramétricos a estándares glTF/GLB web y móviles.
- **Infraestructura Nativa Cerrada y Segura:**
  - Ecosistema de **329 binarios** empaquetados en `app/src/main/jniLibs/arm64-v8a/` con **0 dependencias faltantes**, **0 RPATH/RUNPATH residuales** y 332 enlaces simbólicos sincronizados en tiempo de ejecución.

---

## 🛠️ Especificaciones Técnicas del Proyecto

Las siguientes especificaciones describen la **versión v0.4.6**. Las versiones
de la cadena de scripts se listan en la sección anterior.

| Parámetro | Configuración / Versión |
| :--- | :--- |
| **Nombre de la Aplicación** | Structural Analysis FEA 3D |
| **ID de Paquete (Package Name)** | `com.diamon.civil` |
| **Versión de la Aplicación** | `v0.4.6` (VersionCode: `11`) |
| **SDK de Compilación (Compile SDK)** | **API 37** (Android 17) |
| **SDK Objetivo (Target SDK)** | **API 37** (Android 17) |
| **SDK Mínimo (Min SDK)** | **API 24** (Android 7.0 Nougat o superior) |
| **Arquitectura de Procesador (ABI)** | **`arm64-v8a`** (ARM 64-bit exclusivo, 329 binarios nativos) |
| **Versión de Build-Tools** | `37.0.0` (Platform-Tools: `37.0.1`) |
| **Versión del NDK** | `30.0.14904198` (Android NDK r30) |
| **Versión de CMake** | `4.1.2` |
| **Versión de Gradle** | `9.6.0` (con Android Gradle Plugin `9.5.1`) |
| **Compatibilidad Java / Kotlin** | **Java 11** (`JavaVersion.VERSION_11`), Kotlin `2.2.10`, Compose BOM `2025.05.00` |
| **Publicidad y Consentimiento** | Google AdMob `play-services-ads 25.5.0`, UMP `4.0.0`, `hsdp 2.2.0` |
| **Solucionador FEA Principal** | **CalculiX CCX 2.24** (SPOOLES 2.2 MT + OpenMP) |
| **Modelador CAD** | **OpenCASCADE Technology (OCCT 8.0.0.p1 con glTF)** |
| **Generador de Malla 3D** | **Gmsh 5.0.0** (etiqueta/API de la app) |
| **Concurrencia y Paralelismo** | **oneAPI TBB 2021.13.0** (`tbb` / `tbbmalloc`) |
| **Compresión 3D** | **Google Draco 1.5.7** (`draco_decoder` / `draco_encoder`) |
| **Datos Científicos y Matrices** | **HDF5 2.3.0** / **MEDfile 6.0.1** |
| **Álgebra Lineal Optimizada** | **OpenBLAS 0.3.34** multihilo (ARM64, MAX_THREADS=8) |
| **Motor de Renderizado 3D** | **SceneView 4.18.0** / Google Filament PBR &amp; Unlit |
| **Generador de Reportes PDF** | **iText 7 Core 7.2.5** / Android Graphics PdfDocument |

---

## 📂 Estructura Principal del Repositorio

```
Calculo_Estructural/
├── app/                                    # Módulo principal de la aplicación Android
│   ├── src/main/java/com/diamon/civil/
│   │   ├── core/                           # UI principal, exportadores y utilidades JNI
│   │   ├── solids/                         # Módulo 3D Sólidos (CAD OCCT, Gmsh, visor)
│   │   ├── structural/                     # Módulo de Cálculo Estructural (ccx, diagramas, PDF)
│   │   └── terminal/                       # Módulo Terminal NDK interactivo
│   ├── src/main/cpp/                       # Código fuente nativo C++ (JNI, frd_converter)
│   └── src/main/assets/data/data/.../files/# Assets de ingeniería (OpenCASCADE, Tcl/Tk, etc.)
├── sample_models/                          # Modelos de prueba (STEP, IGES, BREP, GEO, INP)
├── build_openblas_custom.sh                # OpenBLAS 0.3.34 (LP64, MAX_THREADS=8)
├── build_libaec_custom.sh                  # libaec/SZIP 1.1.8
├── build_hdf5_custom.sh                    # HDF5 1.14.6 (C/C++/Fortran/HL/tools)
├── build_medfile_custom.sh                 # MEDfile 6.0.1 sobre HDF5 1.14
├── build_spooles_custom.sh                 # SPOOLES 2.2 MT + corrección CalculiX 2.24
├── build_arpack_custom.sh                  # ARPACK-NG 3.9.1
├── build_onetbb_custom.sh                  # oneTBB 2023.2.0
├── build_draco_custom.sh                   # Google Draco 1.5.9
├── build_rapidjson_custom.sh               # RapidJSON 1.1.0
├── build_tcl_custom.sh                     # Tcl 8.6.18
├── build_tk_custom.sh                      # Tk 8.6.18
├── build_occt_custom.sh                    # OpenCASCADE 8.0.2 + DRAWEXE
├── build_gmsh_hdf5_custom.sh               # Gmsh 4.15.2 con OCCT/HDF5/MED
├── build_vtk_custom.sh                     # VTK 9.7.2 (unica variante VTK)
├── build_calculix_custom.sh                # CalculiX 2.24 (SPOOLES MT, ARPACK, OpenMP)
├── setup-sdk.sh                            # Script de instalación y configuración de Android SDK/NDK
├── preparar_calculix.sh                    # Comprobación del entorno de CalculiX (INSTALL_DEPS=1 opt-in)
├── preparar_opensees.sh                    # Entorno virtual aislado OpenSees (INSTALL_DEPS=1 opt-in)
├── validate_with_opensees.py               # Suite de validación estructural independiente con OpenSees
├── validate_all_presets_calculix_opensees.py # Validación comparativa completa de los 12 presets (CalculiX vs OpenSees)
├── simulate_structural_ui_and_physics.py   # Simulación local y comprobación física de presets con ccx
├── test_all_sample_models.py               # Batería de integración DRAWEXE + Gmsh + CalculiX
├── run_calculix_tests.sh                   # Benchmark de paralelismo multihilo de CalculiX
├── ANALISIS_VALIDACION_ESTRUCTURAL_OPENSEES_CALCULIX.md # Informe científico completo de validación y contrastación física
├── GUIA_VALIDACION_Y_PRUEBAS_LOCALES.md    # Protocolo unificado de validación y pruebas locales
├── MANUAL_USUARIO.md                       # Manual completo de usuario
├── RELEASE_NOTES_v0.4.6.md                 # Notas de la versión actual
├── RELEASE_NOTES_ARCHIVE.md                # Historial de versiones anteriores
├── GEMINI.md                               # Instrucciones de compilación y publicación
```

---

## 🧱 Cadena de Compilación Nativa

Los scripts son autocontenidos: fijan versión y commit, descargan la fuente,
verifican la integridad, compilan con `clang`/`gfortran` de Termux, instalan en
`$FAKE_USR` y comprueban la alineación ELF de 16 KB. **No ejecutan
`pkg update` ni instalan paquetes del sistema**; las dependencias deben estar
presentes antes de empezar.

```bash
export DESTDIR="${DESTDIR:-$HOME/fake_root}"   # prefijo de instalacion
export JOBS="$(nproc)"                          # paralelismo

# 1. Base numerica y compresion cientifica
./build_openblas_custom.sh
./build_libaec_custom.sh
./build_hdf5_custom.sh
./build_medfile_custom.sh

# 2. Solver de CalculiX
./build_spooles_custom.sh
./build_arpack_custom.sh
./build_calculix_custom.sh

# 3. CAD, mallas, visualizacion y utilidades
./build_rapidjson_custom.sh
./build_onetbb_custom.sh
./build_draco_custom.sh
./build_tcl_custom.sh
./build_tk_custom.sh
./build_occt_custom.sh
./build_gmsh_hdf5_custom.sh
./build_vtk_custom.sh
```

Notas:

- `build_calculix_custom.sh` requiere `gfortran` de Termux (que aporta
  `libgomp`) y las librerías de SPOOLES/ARPACK/OpenBLAS ya instaladas en
  `$FAKE_USR`. No requiere `libomp`.
- `build_openblas_custom.sh` compila OpenBLAS con al menos `MAX_THREADS=8`,
  aunque el equipo de compilación tenga menos núcleos. En tiempo de ejecución
  OpenBLAS usa los núcleos disponibles del teléfono, hasta ese máximo.
- `build_tk_custom.sh` requiere Tcl y las bibliotecas X11 de Termux.
- `build_occt_custom.sh` consume Tcl/Tk, RapidJSON, oneTBB y Draco.
- `build_gmsh_hdf5_custom.sh` consume OCCT, HDF5, MED y OpenBLAS; CGNS y
  OpenMP se habilitan solo si están disponibles.
- `build_vtk_custom.sh` es la **única variante VTK** del repositorio. Usa el
  clang de Termux y el NDK solo como fuente de headers y `native_app_glue`;
  enlaza contra GLES/EGL, no contra X11/OpenGL de escritorio.
- `preparar_calculix.sh` y `preparar_opensees.sh` solo comprueban el entorno
  por defecto. Para instalar dependencias en un host Debian/Ubuntu hay que
  pedirlo explícitamente con `INSTALL_DEPS=1`.

---

## 🚀 Guía de Compilación y Construcción

### 1. Configuración Automatizada del SDK de Android
El script `setup-sdk.sh` descarga y prepara el SDK, NDK r30, CMake y genera `local.properties`:
```bash
chmod +x setup-sdk.sh
./setup-sdk.sh
```

### 2. Ejecución de Pruebas Unitarias de Gradle
```bash
./gradlew testDebugUnitTest
```

### 3. Compilación de APK Debug
```bash
./gradlew assembleDebug
```
*Ubicación del APK:* `/tmp/calculoestructural_build/outputs/apk/debug/app-debug.apk`

### 4. Compilación de Producción (Release APK y App Bundle AAB)
```bash
# Compilar APK Release firmado
./gradlew assembleRelease

# Compilar App Bundle (.aab) para Google Play Store
./gradlew bundleRelease
```
*Ubicación de artefactos de producción:*
- **APK Release:** `/tmp/calculoestructural_build/outputs/apk/release/app-release.apk`
- **AAB Bundle:** `/tmp/calculoestructural_build/outputs/bundle/release/app-release.aab`

---

## 📚 Documentación Técnica Adicional

- **[GUIA_TERMINAL_APP_PASO_A_PASO.md](GUIA_TERMINAL_APP_PASO_A_PASO.md)**: Guía completa paso a paso y profunda de uso de la terminal de la app (comandos, scripts, arquitectura, posibilidades y limitaciones).
- **[ANALISIS_VALIDACION_ESTRUCTURAL_OPENSEES_CALCULIX.md](ANALISIS_VALIDACION_ESTRUCTURAL_OPENSEES_CALCULIX.md)**: Informe científico detallado con fundamentos físico-matemáticos (Euler-Bernoulli vs Timoshenko), por qué los resultados son correctos y comparativa de los 12 presets.
- **[GUIA_VALIDACION_Y_PRUEBAS_LOCALES.md](GUIA_VALIDACION_Y_PRUEBAS_LOCALES.md)**: Guía de pruebas locales con CalculiX real y verificación independiente con OpenSees (Módulos de Cálculo Estructural, Sólidos 3D y Terminal).
- **[MANUAL_USUARIO.md](MANUAL_USUARIO.md)**: Manual de uso completo y guía funcional paso a paso.
- **[RELEASE_NOTES_v0.4.6.md](RELEASE_NOTES_v0.4.6.md)**: Notas de la versión actual.
- **[RELEASE_NOTES_ARCHIVE.md](RELEASE_NOTES_ARCHIVE.md)**: Registro histórico de versiones anteriores.
- **[DOCUMENTACION_FDSAN_DRAWEXE.md](DOCUMENTACION_FDSAN_DRAWEXE.md)**: Documentación de compatibilidad con fdsan para DRAWEXE en Android 11+.
- **[DOCUMENTACION_RENOMBRADO_BINARIOS.md](DOCUMENTACION_RENOMBRADO_BINARIOS.md)**: Especificación de librerías dinámicas compartidas y nombres normalizados (332 entradas).
- **[REPORTE_ANALISIS_DEPENDENCIAS.md](REPORTE_ANALISIS_DEPENDENCIAS.md)**: Auditoría y resolución de dependencias dinámicas ELF de los 329 binarios en ARM64-v8a.
- **[REPORTE_CRITICO_RUTAS.md](REPORTE_CRITICO_RUTAS.md)**: Protocolo de saneamiento de RPATH/RUNPATH y purga total de rutas de Termux.
- **[REPORTE_LIMPIEZA_ASSETS.md](REPORTE_LIMPIEZA_ASSETS.md)**: Criterios de limpieza y sincronización selectiva de assets del sistema.

---

### 📖 Manuales de Referencia y Documentación Oficial de Solvers

- **Manual Oficial CalculiX CrunchiX (CCX):** Documentación técnica de teoría de elementos finitos, formulación matemática de elementos, tarjetas de análisis `.inp` y casos de validación: [Manual Oficial CCX 2.24 (PDF)](http://www.dhondt.de/ccx_2.24.pdf) / [Sitio Oficial de CalculiX](https://www.calculix.de).
- **Manual Oficial CalculiX GraphiX (CGX):** Guía completa de pre y post-procesamiento, generación de mallas y visualización de resultados: [Manual Oficial CGX 2.22 (PDF)](http://www.dhondt.de/cgx_2.22.pdf) / [Sitio Oficial](http://www.dhondt.de).
- **Manual Oficial de Usuario Gmsh:** Referencia técnica del generador de mallas 1D/2D/3D y especificación de scripts `.geo`: [https://gmsh.info/doc/texinfo/gmsh.html](https://gmsh.info/doc/texinfo/gmsh.html).
- **Documentación OpenCASCADE Technology (OCCT):** Manual de modelado B-Rep, arquitectura geométrica y DRAW Test Harness: [https://dev.opencascade.org/doc/overview/html/](https://dev.opencascade.org/doc/overview/html/).
- **Documentación The HDF Group (HDF5):** Especificaciones del formato de persistencia científica jerárquica y herramientas de análisis: [https://www.hdfgroup.org](https://www.hdfgroup.org).
- **Documentación Google Draco:** Especificación de algoritmos de compresión geométrica 3D: [https://google.github.io/draco/](https://google.github.io/draco/).
- **Documentación oneAPI Threading Building Blocks (oneTBB):** Guía de arquitectura concurrente y paralelismo de memoria: [https://uxlfoundation.github.io/oneTBB/](https://uxlfoundation.github.io/oneTBB/).

---

- **Versión del proyecto:** v0.4.6 (versionCode 11)
- **Versión incluida de CalculiX:** 2.24
- **Versión incluida de OpenBLAS:** 0.3.34 (MAX_THREADS=8)
- **Versión incluida de OpenCASCADE:** 8.0.0.p1
- **Versión incluida de Gmsh (etiqueta de la app):** 5.0.0
- **Versión objetivo de los scripts:** CalculiX 2.24 · OCCT 8.0.2 · Gmsh 4.15.2 · HDF5 1.14.6 · VTK 9.7.2
- **Copyright de CalculiX:** Guido Dhondt, 1998-2026

## 👤 Autor

**Daniel Diamon**  
Tinaquillo, Cojedes, Venezuela  
Desarrollador independiente