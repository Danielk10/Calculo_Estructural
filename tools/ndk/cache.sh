#!/usr/bin/env bash
# Guarda y restaura la caché privada de prefijos compilados (include/, lib/, bin/, share/)
# y herramientas de host/Bionic en el repositorio privado Danielk10/cae-android-ndk-cache.
# Soporta la pila base (ndk30-base-v1) y overlays de motores open-source (aster, calculix).
# Excluye estrictamente binarios de OpenSees, APK, AAB y claves de firma.
set -euo pipefail

work="${CAE_BUILD_ROOT:-/tmp/cae-android}"
repo="${CAE_CACHE_REPO:-Danielk10/cae-android-ndk-cache}"
base_tag="${CAE_CACHE_TAG:-ndk30-base-v1}"

usage() {
  cat >&2 <<'EOF'
Uso:
  cache.sh save-prefix <abi>                 Empaqueta y sube pila base prefix/<abi> (sin OpenSees)
  cache.sh save-host                         Empaqueta y sube host/py311, host/gcc16 y bionic/
  cache.sh restore-prefix <abi>              Restaura pila base prefix/<abi> con SHA-256
  cache.sh restore-host                      Restaura host/ y bionic/ con SHA-256
  cache.sh restore-all                       Restaura host/bionic y las 5 ABI base disponibles
  cache.sh save-overlay <aster|calculix> <abi>    Guarda overlay compilado del motor en release privado
  cache.sh restore-overlay <aster|calculix> <abi|all>  Restaura overlay compilado del motor
EOF
  exit 2
}

cmd="${1:-}"
[[ -n "$cmd" ]] || usage
shift

need_zstd() {
  command -v zstd >/dev/null 2>&1 || { echo "Instala zstd primero (sudo apt-get install -y zstd)" >&2; exit 1; }
}

ensure_release() {
  local tag="$1" title="$2"
  if ! gh release view "$tag" -R "$repo" >/dev/null 2>&1; then
    gh release create "$tag" -R "$repo" --title "$title" \
      --notes "Private Android NDK r30 (30.0.16248370, 16 KiB) prebuilt cache. Excludes OpenSees binaries, APKs, AABs and signing keys."
  fi
}

upload_asset() {
  local tag="$1" file="$2"
  local sha="$file.sha256"
  (cd "$(dirname "$file")" && sha256sum "$(basename "$file")" > "$(basename "$sha")")
  gh release upload "$tag" "$file" "$sha" --clobber -R "$repo"
}

download_and_extract() {
  local tag="$1" name="$2" dest="$3"
  local tmpd
  tmpd="$(mktemp -d "${TMPDIR:-/tmp}/cae-cache-XXXXXX")"
  trap 'rm -rf "$tmpd"' RETURN
  gh release download "$tag" -R "$repo" -p "$name" -p "$name.sha256" -D "$tmpd"
  (cd "$tmpd" && sha256sum -c "$name.sha256")
  mkdir -p "$dest"
  tar --zstd -xf "$tmpd/$name" -C "$dest"
}

case "$cmd" in
  save-prefix)
    abi="${1:?Indica la ABI (arm64-v8a|x86_64|armeabi-v7a|x86|riscv64)}"
    need_zstd
    test -d "$work/prefix/$abi" || { echo "No existe $work/prefix/$abi" >&2; exit 1; }
    ensure_release "$base_tag" "Android NDK r30 (30.0.16248370) CAE Base Cache"
    tmpd="$(mktemp -d "${TMPDIR:-/tmp}/cae-cache-XXXXXX")"
    trap 'rm -rf "$tmpd"' EXIT
    arc="$tmpd/cae-base-ndk30-$abi.tar.zst"
    tar --zstd -cf "$arc" -C "$work/prefix" \
      --exclude='*OpenSees*' \
      --exclude='*opensees*' \
      --exclude='*/bin/ccx' \
      --exclude='*/lib/libspooles*' \
      --exclude='*/lib/libarpack*' \
      --exclude='*/include/spooles' \
      --exclude='*.apk' \
      --exclude='*.aab' \
      --exclude='*.jks' \
      --exclude='*.keystore' \
      --exclude='__pycache__' \
      "$abi"
    ls -lh "$arc"
    upload_asset "$base_tag" "$arc"
    echo "OK cache subida: $(basename "$arc") -> $repo@$base_tag"
    ;;
  save-host)
    need_zstd
    items=()
    for d in host/py311 host/gcc16 host/vtk-tools bionic; do
      [[ -d "$work/$d" ]] && items+=("$d")
    done
    (( ${#items[@]} > 0 )) || { echo "No hay host/ ni bionic/ en $work" >&2; exit 1; }
    ensure_release "$base_tag" "Android NDK r30 (30.0.16248370) CAE Base Cache"
    tmpd="$(mktemp -d "${TMPDIR:-/tmp}/cae-cache-XXXXXX")"
    trap 'rm -rf "$tmpd"' EXIT
    arc="$tmpd/cae-host-bionic-ndk30.tar.zst"
    tar --zstd -cf "$arc" -C "$work" --exclude='__pycache__' "${items[@]}"
    ls -lh "$arc"
    upload_asset "$base_tag" "$arc"
    echo "OK cache host subida: $(basename "$arc") -> $repo@$base_tag"
    ;;
  restore-prefix)
    abi="${1:?Indica la ABI}"
    need_zstd
    download_and_extract "$base_tag" "cae-base-ndk30-$abi.tar.zst" "$work/prefix"
    echo "OK prefix restaurado en $work/prefix/$abi"
    ;;
  restore-host)
    need_zstd
    download_and_extract "$base_tag" "cae-host-bionic-ndk30.tar.zst" "$work"
    echo "OK host y bionic restaurados en $work"
    ;;
  restore-all)
    need_zstd
    "$0" restore-host
    for abi in arm64-v8a x86_64 armeabi-v7a x86 riscv64; do
      if gh release view "$base_tag" -R "$repo" --json assets -q ".assets[].name" | grep -Fx "cae-base-ndk30-$abi.tar.zst" >/dev/null; then
        "$0" restore-prefix "$abi"
      fi
    done
    ;;
  save-overlay)
    engine="${1:?Indica el motor (aster|calculix)}"
    abi="${2:?Indica la ABI}"
    case "$engine" in
      aster|calculix) ;;
      *) echo "Motor no permitido en caché privada: $engine (solo aster o calculix; nunca opensees)" >&2; exit 2 ;;
    esac
    need_zstd
    p="$work/prefix/$abi"
    test -d "$p" || { echo "No existe $p" >&2; exit 1; }
    tag="ndk30-${engine}-v1"
    ensure_release "$tag" "Android NDK r30 (30.0.16248370) ${engine} Overlay Cache"
    tmpd="$(mktemp -d "${TMPDIR:-/tmp}/cae-cache-XXXXXX")"
    trap 'rm -rf "$tmpd"' EXIT
    list="$tmpd/files.txt"
    (
      cd "$work/prefix"
      if [[ "$engine" == "aster" ]]; then
        find "$abi" \( \
          -path "$abi/lib/aster" -o -path "$abi/lib/aster/*" \
          -o -path "$abi/lib64/aster" -o -path "$abi/lib64/aster/*" \
          -o -path "$abi/share/aster" -o -path "$abi/share/aster/*" \
          -o -path "$abi/share/tfel*" -o -path "$abi/share/tfel*/*" \
          -o -path "$abi/share/mgis*" -o -path "$abi/share/mgis*/*" \
          -o -path "$abi/include/TFEL*" -o -path "$abi/include/TFEL*/*" \
          -o -path "$abi/include/MFront*" -o -path "$abi/include/MFront*/*" \
          -o -path "$abi/include/MGIS*" -o -path "$abi/include/MGIS*/*" \
          -o -name 'libTFEL*' -o -name 'libMFront*' -o -name 'libMTest*' \
          -o -name 'libMFM*' -o -name 'libMTestFileGenerator*' \
          -o -name 'libMGIS*' -o -name 'libAster*' -o -name 'libbib*' \
          -o -name 'mfront*' -o -name 'mtest*' -o -name 'tfel*' \
        \) ! -path '*/__pycache__*' ! -name '*[Oo]pen[Ss]ees*' -print | sort -u
      else
        find "$abi" \( \
          -name 'ccx*' -o -name '*spooles*' -o -name '*arpack*' \
          -o -name '*draco*' -o -name '*rapidjson*' -o -name '*tbb*' \
          -o -name '*freetype*' -o -name '*freeimage*' -o -name 'FreeImage.h' \
          -o -name '*vtk*' -o -name '*VTK*' -o -name '*aec*' -o -name '*sz*' \
          -o -path "$abi/include/spooles*" -o -path "$abi/include/draco*" \
          -o -path "$abi/include/rapidjson*" -o -path "$abi/include/freetype2*" \
          -o -path "$abi/include/tbb*" -o -path "$abi/include/oneapi*" \
          -o -path "$abi/include/vtk*" -o -path "$abi/lib/cmake/vtk*" \
        \) ! -path '*/__pycache__*' ! -name '*[Oo]pen[Ss]ees*' -print | sort -u
      fi
    ) > "$list"
    test -s "$list" || { echo "No se encontraron archivos de $engine en $p" >&2; exit 1; }
    arc="$tmpd/cae-${engine}-ndk30-$abi.tar.zst"
    tar --zstd -cf "$arc" -C "$work/prefix" --no-recursion -T "$list"
    ls -lh "$arc"
    upload_asset "$tag" "$arc"
    echo "OK overlay $engine subido: $(basename "$arc") -> $repo@$tag"
    ;;
  restore-overlay)
    engine="${1:?Indica el motor (aster|calculix)}"
    target_abi="${2:?Indica la ABI o all}"
    case "$engine" in
      aster|calculix) ;;
      *) echo "Motor no permitido: $engine" >&2; exit 2 ;;
    esac
    need_zstd
    tag="ndk30-${engine}-v1"
    if [[ "$target_abi" == "all" ]]; then
      for abi in arm64-v8a x86_64 armeabi-v7a x86 riscv64; do
        if gh release view "$tag" -R "$repo" --json assets -q ".assets[].name" | grep -Fx "cae-${engine}-ndk30-$abi.tar.zst" >/dev/null; then
          download_and_extract "$tag" "cae-${engine}-ndk30-$abi.tar.zst" "$work/prefix"
          echo "OK overlay $engine ($abi) restaurado en $work/prefix/$abi"
        fi
      done
    else
      download_and_extract "$tag" "cae-${engine}-ndk30-$target_abi.tar.zst" "$work/prefix"
      echo "OK overlay $engine ($target_abi) restaurado en $work/prefix/$target_abi"
    fi
    ;;
  *)
    usage
    ;;
esac
