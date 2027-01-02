#!/usr/bin/env bash
# Open CASCADE 8.0.2 COMPLETO para Android NDK r30 (cero Termux, cero Tk/X11):
# FreeType + FreeImage + RapidJSON + Draco (TKDEGLTF/TKXSDRAWGLTF) + oneTBB +
# GLES2/EGL + DRAWEXE -b headless (Tcl 8.6.19) + VTK 9.7.2 (TKIVtk/TKIVtkDraw).
# Incluye parches en occt-android-draw.patch: DRAW headless, alineación ARM32
# en NCollection_IncAllocator, cierre fdsan en OSD_File::Close() y TMPDIR.
source "$(dirname "$0")/android.sh" "$@"

for dep in "$prefix/lib/libtcl8.6.so" "$prefix/include/tcl.h" \
           "$prefix/lib/libfreetype.so" "$prefix/include/freetype2/ft2build.h" \
           "$prefix/lib/libfreeimage.so" "$prefix/include/FreeImage.h" \
           "$prefix/include/rapidjson/rapidjson.h" \
           "$prefix/lib/libdraco.so" "$prefix/include/draco/compression/decode.h" \
           "$prefix/lib/libtbb.so" "$prefix/include/tbb/tbb.h"; do
  test -s "$dep" || { echo "Falta dependencia para OCCT completo: $dep" >&2; exit 1; }
done

vtk_cmake_dir="$(dirname "$(find "$prefix/lib/cmake" -name 'vtk-config.cmake' 2>/dev/null | head -n 1)" 2>/dev/null || true)"
test -f "$vtk_cmake_dir/vtk-config.cmake" || { echo "Falta vtk-config.cmake en $prefix/lib/cmake; ejecuta vtk.sh primero" >&2; exit 1; }

if [[ ! -f "$build/occt/build.ninja" || "${CAE_FRESH_BUILD:-0}" == "1" ]]; then
cmake -S "$src/occt" -B "$build/occt" "${cmake_args[@]}" \
  -DBUILD_LIBRARY_TYPE=Shared \
  -DBUILD_USE_PCH=ON \
  -DBUILD_MODULE_FoundationClasses=ON \
  -DBUILD_MODULE_ModelingData=ON \
  -DBUILD_MODULE_ModelingAlgorithms=ON \
  -DBUILD_MODULE_Visualization=ON \
  -DBUILD_MODULE_ApplicationFramework=ON \
  -DBUILD_MODULE_DataExchange=ON \
  -DBUILD_MODULE_Draw=ON \
  -DUSE_TK=OFF \
  -DUSE_FREETYPE=ON \
  -DUSE_FREEIMAGE=ON \
  -DUSE_RAPIDJSON=ON \
  -DUSE_DRACO=ON \
  -DUSE_TBB=ON \
  -DUSE_GLES2=ON \
  -DUSE_OPENGL=OFF \
  -DUSE_GLX=OFF \
  -DUSE_VTK=ON \
  -DUSE_FFMPEG=OFF \
  -DUSE_OPENVR=OFF \
  -DBUILD_DOC_Overview=OFF \
  -DBUILD_SAMPLES_QT=OFF \
  -DBUILD_SAMPLES_MFC=OFF \
  -D3RDPARTY_DIR="$prefix" \
  -D3RDPARTY_TCL_DIR="$prefix" \
  -D3RDPARTY_TCL_INCLUDE_DIR="$prefix/include" \
  -D3RDPARTY_TCL_LIBRARY_DIR="$prefix/lib" \
  -D3RDPARTY_TCL_LIBRARY="$prefix/lib/libtcl8.6.so" \
  -D3RDPARTY_FREETYPE_DIR="$prefix" \
  -D3RDPARTY_FREETYPE_INCLUDE_DIR="$prefix/include/freetype2" \
  -D3RDPARTY_FREETYPE_INCLUDE_DIR_freetype2="$prefix/include/freetype2" \
  -D3RDPARTY_FREETYPE_INCLUDE_DIR_ft2build="$prefix/include/freetype2" \
  -D3RDPARTY_FREETYPE_LIBRARY_DIR="$prefix/lib" \
  -D3RDPARTY_FREETYPE_LIBRARY="$prefix/lib/libfreetype.so" \
  -D3RDPARTY_FREEIMAGE_DIR="$prefix" \
  -D3RDPARTY_FREEIMAGE_INCLUDE_DIR="$prefix/include" \
  -D3RDPARTY_FREEIMAGE_LIBRARY_DIR="$prefix/lib" \
  -D3RDPARTY_FREEIMAGE_LIBRARY="$prefix/lib/libfreeimage.so" \
  -D3RDPARTY_RAPIDJSON_DIR="$prefix" \
  -D3RDPARTY_RAPIDJSON_INCLUDE_DIR="$prefix/include" \
  -D3RDPARTY_DRACO_DIR="$prefix" \
  -D3RDPARTY_DRACO_INCLUDE_DIR="$prefix/include" \
  -D3RDPARTY_DRACO_LIBRARY_DIR="$prefix/lib" \
  -D3RDPARTY_DRACO_LIBRARY="$prefix/lib/libdraco.so" \
  -D3RDPARTY_TBB_DIR="$prefix" \
  -D3RDPARTY_TBB_INCLUDE_DIR="$prefix/include" \
  -D3RDPARTY_TBB_LIBRARY_DIR="$prefix/lib" \
  -D3RDPARTY_TBB_LIBRARY="$prefix/lib/libtbb.so" \
  -D3RDPARTY_TBBMALLOC_LIBRARY="$prefix/lib/libtbbmalloc.so" \
  -D3RDPARTY_VTK_DIR="$prefix" \
  -D3RDPARTY_VTK_INCLUDE_DIR="$prefix/include/vtk-9.7" \
  -D3RDPARTY_VTK_LIBRARY_DIR="$prefix/lib" \
  -DVTK_DIR="$vtk_cmake_dir" \
  -DINSTALL_TCL=OFF \
  -DINSTALL_FREETYPE=OFF \
  -DINSTALL_FREEIMAGE=OFF \
  -DINSTALL_TBB=OFF \
  -DINSTALL_VTK=OFF \
  -DINSTALL_DIR="$prefix" \
  -DINSTALL_DIR_LIB=lib \
  -DINSTALL_DIR_INCLUDE=include/opencascade \
  -DINSTALL_DIR_BIN=bin \
  -DCMAKE_C_FLAGS_RELEASE="-O1 -g0 -DNDEBUG" \
  -DCMAKE_CXX_FLAGS_RELEASE="-O1 -g0 -DNDEBUG"
fi

cmake --build "$build/occt" --parallel "$jobs"
cmake --install "$build/occt"

test -f "$prefix/include/opencascade/Standard_Version.hxx"
for lib in TKernel TKBRep TKMesh TKDESTEP TKDEIGES TKDESTL TKDEGLTF \
           TKDraw TKTopTest TKXSDRAW TKXSDRAWSTEP TKXSDRAWIGES TKXSDRAWGLTF TKXDEDRAW \
           TKIVtk TKIVtkDraw; do
  test -s "$prefix/lib/lib$lib.so" || { echo "Falta lib$lib.so" >&2; exit 1; }
done

draw_bin="$prefix/bin/DRAWEXE"
if [[ -L "$draw_bin" ]]; then
  real_draw="$(readlink -f "$draw_bin")"
  rm -f "$draw_bin"
  cp -a "$real_draw" "$draw_bin"
fi
test -x "$draw_bin" || { echo "Falta $draw_bin" >&2; exit 1; }
"$STRIP" --strip-unneeded "$draw_bin" "$prefix"/lib/libTK*.so
bash "$tools_dir/check-elf.sh" "$abi" \
  "$draw_bin" \
  "$prefix/lib/libTKernel.so" \
  "$prefix/lib/libTKDraw.so" \
  "$prefix/lib/libTKDEGLTF.so" \
  "$prefix/lib/libTKXSDRAWGLTF.so" \
  "$prefix/lib/libTKIVtk.so" \
  "$prefix/lib/libTKIVtkDraw.so"
