#!/usr/bin/env bash
# Interdit les sorties console dans le code de production : aucune donnée
# financière ne doit pouvoir finir dans un log (CDC, MASVS-STORAGE).
set -euo pipefail
motif='(^|[^A-Za-z_])(print|debugPrint|stdout\.write|stderr\.write|developer\.log|log)\('
if grep -rnE "$motif" domain/lib data/lib app/lib --include='*.dart' \
    | grep -v '\.g\.dart:'; then
  echo "Sortie console interdite dans lib/ (voir ci-dessus)." >&2
  exit 1
fi
echo "Aucune sortie console dans lib/."
