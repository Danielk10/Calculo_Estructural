#!/usr/bin/env bash
# RapidJSON 1.1.0 (header-only) para OCCT TKDEGLTF / TKXSDRAWGLTF.
source "$(dirname "$0")/android.sh" "$@"

test -f "$src/rapidjson/include/rapidjson/rapidjson.h" || {
  echo "Falta fuente rapidjson en $src/rapidjson" >&2
  exit 1
}
rm -rf "$prefix/include/rapidjson"
mkdir -p "$prefix/include"
cp -a "$src/rapidjson/include/rapidjson" "$prefix/include/"
# Upstream RapidJSON fix (3b2441b8): remove broken operator= on const members for Clang 19+ / C++17
sed -i 's|GenericStringRef& operator=(const GenericStringRef& rhs) { s = rhs\.s; length = rhs\.length; }|// operator= removed for Clang/C++17 compatibility (const members)|' \
  "$prefix/include/rapidjson/document.h"
test -f "$prefix/include/rapidjson/document.h"
test -f "$prefix/include/rapidjson/error/en.h"
