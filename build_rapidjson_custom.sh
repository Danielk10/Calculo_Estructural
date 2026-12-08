#!/data/data/com.termux/files/usr/bin/bash
set -euo pipefail

# ---------- Configuracion autocontenida ----------
# RapidJSON 1.1.0 (header-only) para fake_root.
export APP_PREFIX="${APP_PREFIX:-/data/data/com.diamon.civil/files/usr}"
export DESTDIR="${DESTDIR:-${DEST_DIR:-$HOME/fake_root}}"
export FAKE_USR="${FAKE_USR:-$DESTDIR$APP_PREFIX}"
export TMX_PREFIX="${TMX_PREFIX:-/data/data/com.termux/files/usr}"

RAPIDJSON_VERSION="${RAPIDJSON_VERSION:-1.1.0}"
RAPIDJSON_TAG="${RAPIDJSON_TAG:-v1.1.0}"
RAPIDJSON_COMMIT="${RAPIDJSON_COMMIT:-f54b0e47a08782a6131cc3d60f94d038fa6e0a51}"

log() {
  printf '\n=== %s ===\n' "$*"
}

die() {
  printf 'ERROR: %s\n' "$*" >&2
  exit 1
}

need_cmd() {
  local cmd
  for cmd in "$@"; do
    command -v "$cmd" >/dev/null 2>&1 \
      || die "Falta '$cmd' en PATH. Instala los prerrequisitos antes de continuar."
  done
}

need_file() {
  [ -e "$1" ] || die "Falta el archivo: $1"
}

verify_git_commit() {
  local repo="$1"
  local expected="$2"
  local actual
  actual="$(git -C "$repo" rev-parse HEAD)"
  [ "$actual" = "$expected" ] \
    || die "Commit inesperado en $repo: $actual (esperado $expected)."
}

cd "$HOME" || die "No se pudo entrar en $HOME."

# No se ejecuta "pkg update" ni se instala nada automaticamente.
need_cmd git find readelf
mkdir -p "$FAKE_USR/include"

log "Descargando RapidJSON ${RAPIDJSON_VERSION}"
rm -rf "$HOME/rapidjson"
git clone --branch "$RAPIDJSON_TAG" --depth 1 \
  https://github.com/Tencent/rapidjson.git "$HOME/rapidjson"
verify_git_commit "$HOME/rapidjson" "$RAPIDJSON_COMMIT"
need_file "$HOME/rapidjson/include/rapidjson/rapidjson.h"

log "Instalando cabeceras en fake_root"
rm -rf "$FAKE_USR/include/rapidjson"
cp -r "$HOME/rapidjson/include/rapidjson" "$FAKE_USR/include/"

log "Verificando la instalacion"
need_file "$FAKE_USR/include/rapidjson/rapidjson.h"
need_file "$FAKE_USR/include/rapidjson/document.h"
need_file "$FAKE_USR/include/rapidjson/error/en.h"

find "$FAKE_USR/include/rapidjson" -maxdepth 1 -name '*.h' | sort | sed -n '1,12p'

log "RapidJSON ${RAPIDJSON_VERSION} instalado y verificado en $FAKE_USR"
