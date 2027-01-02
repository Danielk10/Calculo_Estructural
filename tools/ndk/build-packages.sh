#!/usr/bin/env bash
# Genera los paquetes de producción de Structural Analysis FEA 3D (CalculiX 2.24 +
# Gmsh 5.0.0 + OCCT 8.0.2 completo + VTK 9.7.2 completo + SceneView):
# - 5 APK separados por ABI para GitHub Releases (nunca AAB en GitHub).
# - 1 AAB de 4 ABI (arm64-v8a, armeabi-v7a, x86, x86_64) para Google Play,
#   auditando el tamaño comprimido por ABI (< 200 MB) y alineación 16 KiB.
# No publica nada automáticamente.
set -euo pipefail

repo="$(cd "$(dirname "$0")/../.." && pwd)"
export ANDROID_SDK_ROOT="${ANDROID_SDK_ROOT:-/tmp/android-sdk}"
export CAE_BUILD_ROOT="${CAE_BUILD_ROOT:-/tmp/cae-android}"
export GRADLE_USER_HOME="${GRADLE_USER_HOME:-/tmp/.gradle}"
export CALCULIX_GRADLE_BUILD_DIR="${CALCULIX_GRADLE_BUILD_DIR:-/tmp/cae-android-build/calculoestructural}"

out_dir="${1:-/tmp/cae-android-releases/calculix}"
mkdir -p "$out_dir"
zipalign="$ANDROID_SDK_ROOT/build-tools/37.0.0/zipalign"
ver="$(grep -E 'versionName\s+"[^"]+"' "$repo/app/build.gradle" | head -n1 | sed -E 's/.*"([^"]+)".*/\1/')"
variant="${CALCULIX_VARIANT:-Release}"
variant_low="${variant,,}"

cd "$repo"

for abi in arm64-v8a x86_64 armeabi-v7a x86 riscv64; do
  echo "=== Generando APK ${variant} ($abi) ==="
  ./gradlew --no-daemon -Pabis="$abi" ":app:assemble${variant}"
  src_apk="$CALCULIX_GRADLE_BUILD_DIR/app/outputs/apk/$variant_low/app-$variant_low.apk"
  [[ -s "$src_apk" ]] || src_apk="$CALCULIX_GRADLE_BUILD_DIR/app/outputs/apk/$variant_low/app-$variant_low-unsigned.apk"
  test -s "$src_apk"
  "$zipalign" -c -P 16 4 "$src_apk"
  dst_apk="$out_dir/StructuralAnalysisFEA3D-${ver}-${abi}.apk"
  cp "$src_apk" "$dst_apk"
  (cd "$out_dir" && sha256sum "$(basename "$dst_apk")" > "$(basename "$dst_apk").sha256")
  ls -lh "$dst_apk"
done

echo "=== Generando AAB ${variant} de 4 ABI (Google Play) ==="
./gradlew --no-daemon -Pabis="arm64-v8a,armeabi-v7a,x86,x86_64" ":app:bundle${variant}"
src_aab="$CALCULIX_GRADLE_BUILD_DIR/app/outputs/bundle/$variant_low/app-$variant_low.aab"
test -s "$src_aab"
dst_aab="$out_dir/StructuralAnalysisFEA3D-${ver}-play-4abi.aab"
cp "$src_aab" "$dst_aab"
(cd "$out_dir" && sha256sum "$(basename "$dst_aab")" > "$(basename "$dst_aab").sha256")

python3 - "$dst_aab" <<'PY'
import sys, zipfile
from pathlib import Path

aab = Path(sys.argv[1])
with zipfile.ZipFile(aab) as zf:
    common = 0
    per_abi = {}
    for info in zf.infolist():
        if info.filename.startswith("base/lib/"):
            parts = info.filename.split("/")
            if len(parts) >= 4:
                per_abi[parts[2]] = per_abi.get(parts[2], 0) + info.compress_size
        else:
            common += info.compress_size
print(f"AAB total: {aab.stat().st_size/1048576:.1f} MiB (base común comprimida: {common/1048576:.1f} MiB)")
for abi, sz in sorted(per_abi.items()):
    est = (common + sz) / 1048576
    print(f"  Play entrega estimada {abi:12s}: {est:6.1f} MiB (límite Google Play: 200 MiB)")
    assert est < 195.0, f"{abi} supera el margen seguro de Google Play ({est:.1f} MiB)"
PY

echo "=== TODOS LOS PAQUETES GENERADOS Y AUDITADOS EN $out_dir ==="
ls -lh "$out_dir"
