#!/usr/bin/env bash
# Ejecutar una vez en Linux x86_64 antes de las compilaciones por ABI.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
work="${CAE_BUILD_ROOT:-/tmp/cae-android-$UID}"
mkdir -p "$work"/{src,dl,host/gcc16/debs,logs}
cd "$work"
exec 9>"$work/.prepare.lock"
flock 9
fetch() {
  local path="$1" digest="$2" url="$3"
  if ! test -f "$path"; then
    curl --http1.1 --fail --location --retry 4 --retry-delay 2 "$url" -o "$path.part" \
      || wget -qO "$path.part" "$url"
    echo "$digest  $path.part" | sha256sum -c -
    mv "$path.part" "$path"
  fi
  echo "$digest  $path" | sha256sum -c -
}
if [[ ! -x host/gcc16/usr/bin/aarch64-linux-gnu-gfortran-16 ]]; then
  while read -r name digest path; do
    fetch "host/gcc16/debs/$name.deb" "$digest" "https://deb.debian.org/debian/$path"
    dpkg-deb -x "host/gcc16/debs/$name.deb" host/gcc16
  done < "$here/gfortran.lock"
fi
while read -r archive name digest url; do
  if [[ -n "${CAE_SOURCES:-}" && " $CAE_SOURCES " != *" $name "* ]]; then continue; fi
  fetch "dl/$archive" "$digest" "$url"
  case "$name" in
    spooles|spooles-corr|calculix|freeimage) continue ;;
  esac
  if [[ ! -d src/$name ]]; then
    stage="$(mktemp -d "$work/src/.extract-XXXXXX")"
    tar xf "dl/$archive" --strip-components=1 --exclude='*/gcc/testsuite' \
      --exclude='*/libstdc++-v3/testsuite' -C "$stage"
    echo "$digest" > "$stage/.source-sha256"
    mv -T "$stage" "src/$name"
  fi
  [[ $(cat "src/$name/.source-sha256") == "$digest" ]] || {
    echo "No se puede confirmar la revisión en src/$name. Usa un directorio de trabajo vacío." >&2
    exit 1
  }
done < "$here/sources.lock"
while read -r name rev branch url; do
  [[ -n "${CAE_SOURCES:-}" && " $CAE_SOURCES " != *" $name "* ]] && continue
  if [[ ! -d src/$name ]]; then
    hg clone -q -b "$branch" -u "$rev" "$url" "src/$name"
  fi
  actual="$(hg -R "src/$name" id -i | sed 's/+$//')"
  [[ "${actual:0:${#rev}}" == "$rev" ]] || {
    echo "Revisión inesperada en src/$name: $actual (esperada $rev)" >&2
    exit 1
  }
done < "$here/hg.lock"
for file in "$here"/patches/*.patch; do
  case "$(basename "$file")" in
    gomp-*|gfortran-*) tree=gcc ;;
    *) tree="$(basename "$file" | cut -d- -f1)" ;;
  esac
  if [[ -n "${CAE_SOURCES:-}" && " $CAE_SOURCES " != *" $tree "* ]]; then continue; fi
  if ! patch --dry-run --silent -R -f -p1 -d "src/$tree" < "$file" >/dev/null; then
    patch --batch --forward -p1 -d "src/$tree" < "$file"
  fi
done
if [[ ! -x host/py311/bin/python3.11 ]]; then
  mkdir -p host/pybuild
  (
    cd host/pybuild
    "$work/src/python/configure" --prefix="$work/host/py311" --without-ensurepip --disable-test-modules CFLAGS=-O1
    make -j"${JOBS:-$(nproc)}"
    make install
  )
fi
host/py311/bin/python3.11 -c 'import sys, zlib, sysconfig; assert sys.version_info[:3] == (3, 11, 18)'
