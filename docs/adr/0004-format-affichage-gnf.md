# 0004 — Format d'affichage des montants

Date : 2026-12-09 · Statut : acceptée

## Contexte
Le CDC demande « 5 000 000 GNF » : groupes de trois chiffres séparés par des
espaces, unité GNF, jamais de décimales.

## Décision
`formaterGnf` (`domain/lib/src/argent/format_gnf.dart`), écrit à la main
plutôt qu'avec `intl` pour garder le domaine sans dépendance :

- séparateur de milliers et espace avant « GNF » : **espace insécable**
  U+00A0. Visuellement identique au CDC, mais un montant ne se coupe jamais
  en fin de ligne ;
- négatif : signe moins typographique U+2212 (« −1 500 GNF ») ;
- `avecUnite: false` pour les colonnes de tableau.

`analyserMontantGnf` lit une saisie : chiffres, espaces ordinaires,
insécables ou fines, « GNF » facultatif, signe moins ASCII ou typographique.
Refus (`null`) de toute décimale, lettre, signe « + » ou valeur hors int64.

## Conséquences
- **Écart mineur avec le CDC** : le caractère d'espace n'est pas U+0020. Les
  tests vérifient qu'en remplaçant U+00A0 par une espace on obtient exactement
  le texte du CDC.
- CLDR `fr` utilise l'espace fine insécable U+202F ; on garde U+00A0, plus
  lisible sur les petites polices Android. À revoir si Yaya préfère.
