#!/usr/bin/env bash
# Construit la version web (ADR 0012) dans app/build/web.
#
#   tool/construire_web.sh [base-href]     # défaut : /finance-stricte/
#
# - sqlite3mc.wasm : SQLite3MultipleCiphers compilé en WebAssembly, publié
#   par sqlite3.dart, même version que le paquet sqlite3 du pubspec.lock.
#   Empreinte SHA-256 vérifiée : un binaire différent n'est jamais servi.
# - WebAssembly seulement (int64 exact) : la sortie JavaScript est retirée.
# - ressources.json et sw.js : cache hors ligne de cette version.
set -euo pipefail

BASE_HREF="${1:-/finance-stricte/}"
SQLITE3_VERSION="3.9.3"
SQLITE3MC_SHA256="92f4d05a91b3a89b6d68720cd16c46c1a455c23f4a5c2e447259ed84c168bb2f"

racine="$(cd "$(dirname "$0")/.." && pwd)"
app="$racine/app"

verrou=$(awk '/^  sqlite3:/{f=1} f && /^    version:/{gsub(/"/, "", $2); print $2; exit}' \
  "$racine/pubspec.lock")
if [[ "$verrou" != "$SQLITE3_VERSION" ]]; then
  echo "sqlite3 $verrou dans pubspec.lock, $SQLITE3_VERSION attendu : mettre à jour ce script." >&2
  exit 1
fi

wasm="$app/web/sqlite3mc.wasm"
if [[ ! -f "$wasm" ]] || ! echo "$SQLITE3MC_SHA256  $wasm" | sha256sum -c --quiet 2>/dev/null; then
  curl -fsSL -o "$wasm" \
    "https://github.com/simolus3/sqlite3.dart/releases/download/sqlite3-$SQLITE3_VERSION/sqlite3mc.wasm"
fi
echo "$SQLITE3MC_SHA256  $wasm" | sha256sum -c --quiet

cd "$app"
flutter build web --release --wasm --no-web-resources-cdn \
  --no-source-maps --base-href "$BASE_HREF"

sortie="$app/build/web"
rm -f "$sortie"/main.dart.js "$sortie"/main.dart.js.map \
  "$sortie"/flutter.js.map "$sortie"/flutter_service_worker.js
# Symboles de débogage de CanvasKit / Skwasm : inutiles en production.
find "$sortie/canvaskit" -name '*.symbols' -delete

# Liste des ressources à garder hors ligne (chemins relatifs à la portée).
# canvaskit/ : seule la variante chargée est gardée, par sw.js.
(
  cd "$sortie"
  {
    echo '.'
    find . -type f ! -name sw.js ! -name ressources.json ! -name '.*' \
      ! -path './canvaskit/*' \
      | sed 's|^\./||' | LC_ALL=C sort
  } | python3 -c 'import json,sys; print(json.dumps([l.strip() for l in sys.stdin if l.strip()]))' \
    > ressources.json
  version=$(cat ressources.json $(python3 -c 'import json; print(" ".join(f for f in json.load(open("ressources.json")) if f != "."))') \
    | sha256sum | cut -c1-16)
  sed -i "s/__VERSION__/$version/" sw.js
  echo "Version web : $version"
)
