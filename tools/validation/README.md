# Comprobación numérica de sólidos y estructuras

Desde la raíz del proyecto, con JDK 21, g++, Python 3.9 o superior, qemu-user, el NDK y los prefijos Android ya compilados, se ejecuta el siguiente comando.

```bash
export CAE_BUILD_ROOT=/tmp/cae-android
export ANDROID_NDK_HOME=/tmp/android-sdk/ndk/30.0.16248370
python3 tools/validation/check-qemu.py
```

Para limitar la ejecución a una ABI se añade su nombre al comando. Por defecto se validan arm64-v8a, armeabi-v7a, x86 y x86_64. Cada ABI necesita su prefijo con Gmsh, CalculiX y bibliotecas, además del cargador y la imagen Bionic en `bionic/<abi>/system`. Para ejecutar riscv64 se necesita una imagen compatible con esa arquitectura.

El script compila los generadores de entrada de la aplicación en el equipo anfitrión y ejecuta los binarios Android con QEMU. Usa una carpeta temporal por arquitectura. Comprueba el código de salida y la finalización del cálculo antes de leer el DAT. En el sólido también compara el lector de desplazamientos del FRD y las tensiones de los puntos de integración.

## Referencias y resultados

Las cuatro ABI anteriores dieron los siguientes resultados con CalculiX 2.24, Gmsh 5.0 y OpenCASCADE 8.0.2. Se empleó E = 200 GPa y un coeficiente de Poisson nulo para aislar la respuesta axial.

| Caso | Referencia | Resultado |
| --- | --- | --- |
| C3D8, bloque de 100 × 10 × 10 mm con tracción de 1000 N | PL/EA y P/A | 0,005 mm y 10 MPa |
| B31, viga descargada | 0 mm | 0 mm |
| B31, HEB200 con 10 kN axiales | PL/EA | 0,0128041 mm |
| B31, HEB200 con momento de 1 kN·m | ML²/(2EI) | 0,175562 mm |
| B31, sección de 100 × 100 mm con 10 kN axiales | PL/EA | 0,010 mm |
| B31, sección de 100 × 100 mm con fuerza transversal de −1 kN | −1,600 mm por Euler-Bernoulli | −1,601 mm |
| B31, sección de 100 × 100 mm con momento de 1 kN·m | ML²/(2EI) | 1,200 mm |
| CPS4, tensión plana con dos cargas de 5 kN | PL/EA | 0,010 mm en ambos nodos del borde cargado |

Los voladizos miden 2 m y tienen 20 elementos. El rectángulo equivalente del HEB200 conserva el área y la inercia en el plano. La torsión y la flexión en el otro eje requieren una comprobación independiente. Para flexión con fuerza transversal se acepta una diferencia relativa de hasta 0,3 % frente a la referencia sin deformación por cortante. Las demás comparaciones usan una tolerancia relativa de 10⁻⁵ y absoluta de 10⁻¹² en las unidades que compara el script.

## Interpretación de los informes

- En sólidos, el DAT proporciona las tensiones en los puntos de integración. El FRD permite obtener desplazamientos si el DAT no contiene resultados utilizables. Los máximos corresponden al último incremento leído. Un cálculo interrumpido queda bloqueado para exportación hasta completarse uno nuevo.
- En estructuras, las cargas de barra y las liberaciones M33 se resuelven por rigidez directa en XY. Cuando el informe usa desplazamientos de CalculiX, identifica por separado las reacciones y acciones procedentes del cálculo de rigidez directa.
- El balance compara fuerzas de traslación por eje. La tolerancia en N es 10⁻⁶ + 10⁻⁸ × máx(|fuerza aplicada|, |reacción|). Este control no evalúa el equilibrio de momentos ni certifica capacidad resistente.
- En placas, los esfuerzos se evalúan en el centro del elemento. El método de interpolación del cortante se basa en [MITC4](https://web.mit.edu/kjb/www/Publications_Prior_to_1998/Displacement_and_Stress_Convergence_of_the_MITC_Plate_Bending_Elements.pdf).
- Antes de reutilizar modelos guardados con versiones previas, revisar las cargas nodales. El editor antiguo podía agregar fuerzas en los extremos al asignar una carga de barra. Una carga ya almacenada podría ser intencionada y se conserva.
