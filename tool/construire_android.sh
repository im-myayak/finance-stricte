#!/usr/bin/env bash
# Paquet Android publié (AAB) pour le test fermé Google Play (lot 6).
# Dart obscurci ; symboles gardés hors du paquet pour relire une pile.
# Signé si app/android/key.properties existe (docs/beta/test-ferme-google-play.md).
set -euo pipefail
cd "$(dirname "$0")/../app"
flutter build appbundle --release \
  --obfuscate --split-debug-info=build/symboles \
  "$@"
echo "AAB : app/build/app/outputs/bundle/release/app-release.aab"
echo "Symboles Dart (à garder, hors dépôt) : app/build/symboles"
