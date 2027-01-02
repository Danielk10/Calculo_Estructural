#!/usr/bin/env bash
# Validación real bajo Android QEMU de Open CASCADE 8.0.2 DRAWEXE -b headless
# (compilado con -DBUILD_MODULE_Draw=ON -DUSE_TK=OFF, solo libtcl8.6.so, cero Tk/X11).
# Prueba: pload ALL, box, booleana bcut, writebrep, writeiges + igesread + sewing + mkvolume,
# y mallado 3D en Gmsh 5.0.0 desde el BREP generado.
source "$(dirname "$0")/android.sh" "$@"

draw_bin="$prefix/bin/DRAWEXE"
test -x "$draw_bin" || { echo "Falta $draw_bin" >&2; exit 1; }

# Comprobar que DRAWEXE y toolkits clave (incluidos GLTF y VTK) no enlazan libtk ni libX11
for f in "$draw_bin" \
         "$prefix/lib/libTKDraw.so" \
         "$prefix/lib/libTKTopTest.so" \
         "$prefix/lib/libTKXSDRAW.so" \
         "$prefix/lib/libTKDEGLTF.so" \
         "$prefix/lib/libTKXSDRAWGLTF.so" \
         "$prefix/lib/libTKIVtk.so" \
         "$prefix/lib/libTKIVtkDraw.so"; do
  test -s "$f" || { echo "Falta $f" >&2; exit 1; }
  bash "$tools_dir/check-elf.sh" "$abi" "$f"
  if "$READELF" -d "$f" | grep -E 'libtk|libX11|libxcb|libXft|libfontconfig' >/dev/null; then
    echo "ERROR: $f enlaza Tk/X11 prohibido" >&2
    "$READELF" -d "$f" | grep NEEDED >&2
    exit 1
  fi
done

case "$abi" in
  riscv64)
    echo "[$abi] Auditoría estática ELF de DRAWEXE headless OK (sin system.img QEMU oficial)."
    exit 0
    ;;
esac

tmp="$(mktemp -d "$work/verify-draw-$abi-XXXXXX")"
trap 'rm -rf "$tmp"' EXIT

# Localizar recursos DrawResources (DrawPlugin)
draw_res=""
for cand in \
  "$prefix/share/opencascade/resources/DrawResources" \
  "$prefix/share/opencascade/src/DrawResources" \
  "$prefix/src/DrawResources"; do
  if [[ -f "$cand/DrawPlugin" ]]; then
    draw_res="$cand"
    break
  fi
done
test -n "$draw_res" || { echo "No se encontró DrawPlugin en $prefix" >&2; exit 1; }

cat > "$tmp/test_draw.tcl" <<EOF
pload ALL
pload VIS
box b1 10 10 10
box b2 2 2 2 6 6 6
bcut b_cut b1 b2
writebrep b_cut "$tmp/cut.brep"
puts "DRAW_BREP_OK"
# Flujo IGES + sewing + mkvolume (usado por Calculo_Estructural/GmshRunner)
brepiges b1 "$tmp/box.iges"
igesread "$tmp/box.iges" ig *
sewing s 0.1 ig
mkvolume v s
writebrep v "$tmp/sewn.brep"
puts "DRAW_IGES_SEW_OK"
exit
EOF

# Android real provee libEGL/libGLESv2/libGLESv3/libandroid en /system/lib*;
# el rootfs mínimo de QEMU solo trae libc/libm/libdl/liblog/libz, así que
# exponemos los stubs oficiales del sysroot NDK únicamente durante esta prueba.
stub_dir="$tmp/ndk-platform-stubs"
mkdir -p "$stub_dir"
for syslib in libEGL.so libGLESv2.so libGLESv3.so libandroid.so; do
  if [[ -f "$toolchain/sysroot/usr/lib/$stl_dir/$api/$syslib" ]]; then
    cp "$toolchain/sysroot/usr/lib/$stl_dir/$api/$syslib" "$stub_dir/"
  fi
done

echo "=== [$abi] DRAWEXE -b headless (OCCT 8.0.2 completo + GLTF + VTK sin Tk/X11) ==="
env \
  RUNTIME_LIBS="$prefix/lib:$stub_dir" \
  CASROOT="$prefix/share/opencascade" \
  CSF_OCCTResourcePath="$(dirname "$draw_res")" \
  DRAWHOME="$draw_res" \
  DRAWDEFAULT="$draw_res/DrawDefault" \
  CSF_DrawPluginDefaults="$draw_res" \
  CSF_DrawDefaults="$draw_res" \
  TCL_LIBRARY="$prefix/lib/tcl8.6" \
  bash "$tools_dir/run-android.sh" "$abi" "$draw_bin" -b -f "$tmp/test_draw.tcl" 2>&1 | tee "$tmp/draw.out"

if grep -E "Cannot load plugin|dlopen failed|cannot locate symbol" "$tmp/draw.out" >/dev/null; then
  echo "ERROR: Falló carga de plugin OCCT/GLTF/VTK en DRAWEXE" >&2
  exit 1
fi
grep -F "DRAW_BREP_OK" "$tmp/draw.out" >/dev/null
grep -F "DRAW_IGES_SEW_OK" "$tmp/draw.out" >/dev/null
test -s "$tmp/cut.brep"
test -s "$tmp/sewn.brep"

# Verificar mallado 3D en Gmsh 5.0.0 a partir del BREP cosido por DRAWEXE
cat > "$tmp/mesh.geo" <<EOF
SetFactory("OpenCASCADE");
Merge "$tmp/sewn.brep";
Mesh.MeshSizeMax = 4.0;
EOF
bash "$tools_dir/run-android.sh" "$abi" "$prefix/bin/gmsh" "$tmp/mesh.geo" -3 -format msh2 -o "$tmp/sewn.msh" 2>&1 | tee "$tmp/gmsh.out"
test -s "$tmp/sewn.msh"
echo "=== [$abi] DRAWEXE -b HEADLESS + GMSH VERIFICADO OK ==="
