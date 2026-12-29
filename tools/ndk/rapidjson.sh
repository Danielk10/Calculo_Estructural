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
test -f "$prefix/include/rapidjson/document.h"
test -f "$prefix/include/rapidjson/error/en.h"
