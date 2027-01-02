#!/usr/bin/env bash
# VTK 9.7.2 (GLES/EGL nativo Android, cero X11, cero Termux) para Calculo_Estructural
# y enlace con OCCT 8.0.2 (-DUSE_VTK=ON -> TKIVtk / TKIVtkDraw).
source "$(dirname "$0")/android.sh" "$@"

test -s "$prefix/lib/libfreetype.so" || { echo "Falta libfreetype.so; ejecuta freetype.sh primero" >&2; exit 1; }

# 1. Compilar VTKCompileTools nativo del anfitrión Linux x86_64 (una sola vez en $work/host/vtk-tools)
host_vtk="$work/host/vtk-tools"
if [[ ! -x "$host_vtk/bin/vtkWrapHierarchy-9.7" ]] || ! file "$host_vtk/bin/vtkWrapHierarchy-9.7" | grep -q 'x86-64'; then
  rm -rf "$host_vtk" "$work/host/vtk-tools-build"
  env -u CC -u CXX -u CFLAGS -u CXXFLAGS -u CPPFLAGS -u LDFLAGS -u AR -u RANLIB -u STRIP -u PKG_CONFIG_PATH \
    cmake -S "$src/vtk" -B "$work/host/vtk-tools-build" -G Ninja \
      -DCMAKE_C_COMPILER=/usr/bin/cc \
      -DCMAKE_CXX_COMPILER=/usr/bin/c++ \
      -DCMAKE_BUILD_TYPE=Release \
      -DCMAKE_INSTALL_PREFIX="$host_vtk" \
      -DVTK_BUILD_COMPILE_TOOLS_ONLY=ON \
      -DVTK_BUILD_TESTING=OFF
  env -u CC -u CXX -u CFLAGS -u CXXFLAGS -u CPPFLAGS -u LDFLAGS \
    cmake --build "$work/host/vtk-tools-build" --parallel "$jobs"
  cmake --install "$work/host/vtk-tools-build"
  rm -rf "$work/host/vtk-tools-build"
fi
file "$host_vtk/bin/vtkWrapHierarchy-9.7" | grep -q 'x86-64' || { echo "vtkWrapHierarchy no es x86-64 host" >&2; exit 1; }
vtk_tools_dir="$(dirname "$(find "$host_vtk" -name 'vtkcompiletools-config.cmake' | head -n 1)")"
test -f "$vtk_tools_dir/vtkcompiletools-config.cmake"
# VTKCompileTools son ejecutables x86_64 del anfitrión: ignorar comprobación de puntero 32/64-bit del destino
vtk_tools_ver="$vtk_tools_dir/vtkcompiletools-config-version.cmake"
if [[ -f "$vtk_tools_ver" ]] && grep -q 'PACKAGE_VERSION_UNSUITABLE TRUE' "$vtk_tools_ver"; then
  sed -i '/if(NOT CMAKE_SIZEOF_VOID_P/,/endif()/d' "$vtk_tools_ver"
fi
# Propagar --target y --sysroot al comando clang++ -dM -E de VTKCompileTools en compilación cruzada (32-bit/riscv64)
for vct_cfg in "$src/vtk/CMake/vtkcompiletools-config.cmake.in" "$vtk_tools_dir/vtkcompiletools-config.cmake"; do
  if [[ -f "$vct_cfg" ]] && ! grep -q 'CMAKE_CXX_COMPILER_TARGET' "$vct_cfg"; then
    python3 - "$vct_cfg" <<'PY'
from pathlib import Path
import sys
p = Path(sys.argv[1])
s = p.read_text()
needle = '    separate_arguments(_compile_tools_flags NATIVE_COMMAND "${CMAKE_CXX_FLAGS}")\n'
assert needle in s, f"No se encontró separate_arguments en {p}"
patch = (
    needle
    + '    if (CMAKE_SYSROOT)\n'
    + '      set(_compile_tools_flags "--sysroot=${CMAKE_SYSROOT}" ${_compile_tools_flags})\n'
    + '    endif ()\n'
    + '    if (CMAKE_CXX_COMPILER_TARGET)\n'
    + '      set(_compile_tools_flags "--target=${CMAKE_CXX_COMPILER_TARGET}" ${_compile_tools_flags})\n'
    + '    endif ()\n'
)
p.write_text(s.replace(needle, patch, 1))
PY
  fi
done

# 2. Parches mínimos de compatibilidad Bionic y cross-compile (idempotentes)
mmapio="$src/vtk/ThirdParty/netcdf/vtknetcdf/libsrc/mmapio.c"
if grep -q 'extern void \*mremap' "$mmapio" && ! grep -q '__BIONIC__' "$mmapio"; then
  sed -i '/extern void \*mremap/i #ifndef __BIONIC__' "$mmapio"
  sed -i '/extern void \*mremap/a #endif' "$mmapio"
fi

proj_cmake="$src/vtk/ThirdParty/libproj/vtklibproj/CMakeLists.txt"
if grep -q 'set(EXE_SQLITE3 "\$<TARGET_FILE:VTK::sqlitebin>")' "$proj_cmake" && ! grep -q 'NOT DEFINED EXE_SQLITE3' "$proj_cmake"; then
  sed -i 's|set(EXE_SQLITE3 "\$<TARGET_FILE:VTK::sqlitebin>")|if (NOT DEFINED EXE_SQLITE3 OR NOT EXE_SQLITE3)\n  set(EXE_SQLITE3 "$<TARGET_FILE:VTK::sqlitebin>")\nendif ()|' "$proj_cmake"
fi
host_sqlite3="$(command -v sqlite3 || true)"
test -x "$host_sqlite3" || { echo "Falta sqlite3 en el anfitrión (apt-get install sqlite3)" >&2; exit 1; }

compat="$build/vtk-compat"
mkdir -p "$compat/sys"
cat > "$compat/sys/termios.h" <<'EOF'
#include <termios.h>
EOF

# 3. Compilar android_native_app_glue + stub android_main con NDK r30 (sin Termux)
glue_dir="$ndk/sources/android/native_app_glue"
test -f "$glue_dir/android_native_app_glue.c" || { echo "Falta $glue_dir/android_native_app_glue.c" >&2; exit 1; }
"$CC" $flags -O2 -I"$glue_dir" -c "$glue_dir/android_native_app_glue.c" -o "$compat/native_app_glue.o"
cat > "$compat/android_main_stub.c" <<'EOF'
#include <android_native_app_glue.h>
void android_main(struct android_app* app) { (void)app; }
EOF
"$CC" $flags -O2 -I"$glue_dir" -c "$compat/android_main_stub.c" -o "$compat/android_main_stub.o"
"$AR" rcs "$compat/libandroid_glue.a" "$compat/native_app_glue.o" "$compat/android_main_stub.o"

vtk_cflags="$flags -O2 -g0 -I$compat -I$glue_dir -I$prefix/include -Wno-implicit-function-declaration"
vtk_cxxflags="$flags -O2 -g0 -I$compat -I$glue_dir -I$prefix/include -Wno-implicit-function-declaration"
vtk_ldflags="$ldflags -L$compat -L$prefix/lib -landroid_glue -llog -landroid -lEGL -lGLESv2 -lm"

if [[ ! -f "$build/vtk/build.ninja" || "${CAE_FRESH_BUILD:-0}" == "1" ]]; then
cmake -S "$src/vtk" -B "$build/vtk" "${cmake_args[@]}" \
  -DVTKCompileTools_DIR="$vtk_tools_dir" \
  -DEXE_SQLITE3="$host_sqlite3" \
  -DHAVE_MREMAP:BOOL=ON \
  -DCMAKE_C_FLAGS="$vtk_cflags" \
  -DCMAKE_CXX_FLAGS="$vtk_cxxflags" \
  -DCMAKE_C_FLAGS_RELEASE="-O2 -g0 -DNDEBUG" \
  -DCMAKE_CXX_FLAGS_RELEASE="-O2 -g0 -DNDEBUG" \
  -DCMAKE_SHARED_LINKER_FLAGS="$vtk_ldflags" \
  -DCMAKE_MODULE_LINKER_FLAGS="$vtk_ldflags" \
  -DCMAKE_EXE_LINKER_FLAGS="$vtk_ldflags" \
  -DCMAKE_PLATFORM_NO_VERSIONED_SONAME=ON \
  -DBUILD_SHARED_LIBS=ON \
  -DVTK_BUILD_TESTING=OFF \
  -DVTK_BUILD_DOCUMENTATION=OFF \
  -DBUILD_EXAMPLES=OFF \
  -DVTK_USE_X=OFF \
  -DVTK_OPENGL_USE_GLES=ON \
  -DVTK_OPENGL_HAS_EGL=ON \
  -DVTK_OPENGL_HAS_OSMESA=OFF \
  -DVTK_MODULE_USE_EXTERNAL_VTK_freetype=ON \
  -DVTK_MODULE_USE_EXTERNAL_VTK_zlib=ON \
  -DFREETYPE_INCLUDE_DIRS="$prefix/include/freetype2" \
  -DFREETYPE_LIBRARY="$prefix/lib/libfreetype.so" \
  -DVTK_GROUP_ENABLE_StandAlone=WANT \
  -DVTK_GROUP_ENABLE_Rendering=YES \
  -DVTK_GROUP_ENABLE_Qt=NO \
  -DVTK_GROUP_ENABLE_Views=NO \
  -DVTK_GROUP_ENABLE_Web=NO \
  -DVTK_GROUP_ENABLE_MPI=NO \
  -DVTK_GROUP_ENABLE_Imaging=NO \
  -DVTK_MODULE_ENABLE_VTK_CommonCore=YES \
  -DVTK_MODULE_ENABLE_VTK_CommonDataModel=YES \
  -DVTK_MODULE_ENABLE_VTK_CommonExecutionModel=YES \
  -DVTK_MODULE_ENABLE_VTK_FiltersCore=YES \
  -DVTK_MODULE_ENABLE_VTK_FiltersGeneral=YES \
  -DVTK_MODULE_ENABLE_VTK_FiltersModeling=YES \
  -DVTK_MODULE_ENABLE_VTK_FiltersSources=YES \
  -DVTK_MODULE_ENABLE_VTK_ImagingCore=YES \
  -DVTK_MODULE_ENABLE_VTK_IOImage=YES \
  -DVTK_MODULE_ENABLE_VTK_IOLegacy=YES \
  -DVTK_MODULE_ENABLE_VTK_IOXML=YES \
  -DVTK_MODULE_ENABLE_VTK_IOXMLParser=YES \
  -DVTK_MODULE_ENABLE_VTK_IOGeometry=YES \
  -DVTK_MODULE_ENABLE_VTK_IOPLY=YES \
  -DVTK_MODULE_ENABLE_VTK_RenderingCore=YES \
  -DVTK_MODULE_ENABLE_VTK_RenderingFreeType=YES \
  -DVTK_MODULE_ENABLE_VTK_RenderingOpenGL2=YES \
  -DVTK_MODULE_ENABLE_VTK_RenderingUI=YES \
  -DVTK_MODULE_ENABLE_VTK_RenderingContext2D=YES \
  -DVTK_MODULE_ENABLE_VTK_ChartsCore=YES \
  -DVTK_MODULE_ENABLE_VTK_InteractionStyle=YES
fi

cmake --build "$build/vtk" --parallel "$jobs"
cmake --install "$build/vtk"

# Normalizar symlinks versionados de VTK a .so planos, eliminar símbolos de depuración y auditar ELF 16 KiB + GLES/EGL
python3 - <<PY
from pathlib import Path
import shutil
lib_dir = Path("$prefix/lib")
for p in sorted(lib_dir.glob("libvtk*.so")):
    if p.is_symlink():
        real = p.resolve()
        p.unlink()
        shutil.copy2(real, p)
for p in sorted(lib_dir.glob("libvtk*.so.*")):
    p.unlink()
PY

mapfile -t vtk_libs < <(find "$prefix/lib" -maxdepth 1 -name 'libvtk*.so' -type f | sort)
(( ${#vtk_libs[@]} > 0 )) || { echo "No se instalaron libvtk*.so" >&2; exit 1; }
"$STRIP" --strip-unneeded "${vtk_libs[@]}"

vtk_gl="$(find "$prefix/lib" -maxdepth 1 -name 'libvtkRenderingOpenGL2*.so' | head -n 1)"
test -s "$vtk_gl" || { echo "Falta libvtkRenderingOpenGL2*.so" >&2; exit 1; }
"$READELF" -d "$vtk_gl" | grep -E 'libGLESv2|libGLESv3' >/dev/null || { echo "VTK no enlaza GLES" >&2; exit 1; }
"$READELF" -d "$vtk_gl" | grep -E 'libGL\.so|libX11' >/dev/null && { echo "VTK enlaza OpenGL/X11 de escritorio" >&2; exit 1; } || true

bash "$tools_dir/check-elf.sh" "$abi" "${vtk_libs[@]}"
