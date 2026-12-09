# 0002 — Montants : type `Gnf` sur int64

Date : 2026-12-09 · Statut : acceptée

## Contexte
Le CDC impose des montants entiers en GNF (int64), jamais de virgule
flottante. En Dart natif, `int` est un int64 qui **déborde sans erreur**
(`max + 1 == min`).

## Décision
Classe valeur `Gnf` (`domain/lib/src/argent/gnf.dart`) :

- `+`, `-`, négation et `fois(n)` détectent le débordement et lèvent
  `DepassementCapaciteGnf` au lieu de boucler.
- `pourcentage(p, arrondi:)` : `p` entre 0 et 100, calcul en `BigInt`, sens
  d'arrondi **obligatoire** (`Arrondi.versLeBas` = plancher,
  `Arrondi.versLeHaut` = plafond). Chaque règle choisit son arrondi : par
  exemple R1 arrondira la part épargnée vers le haut.
- `toString()` renvoie `Gnf(***)` : un montant ne peut pas fuir dans un log par
  une interpolation distraite (exigence « aucune donnée financière dans les
  logs »). L'affichage passe par `formaterGnf` (ADR 0004).
- Aucun `double` dans l'API.

Stockage en base : colonne `INTEGER` (int64 SQLite), convertie par un
`TypeConverter` Drift au lot 1.

## Conséquences
- Pas de cible web (où `int` n'est pas un int64) : hors périmètre.
- Les messages d'erreur ne contiennent jamais de montant (testé).
