# 0007 — Journal en ajout seul chaîné par HMAC-SHA256

Date : 2026-12-09 · Statut : acceptée

## Contexte
R5 impose un journal en ajout seul, chaîné, où une erreur se corrige par une
annulation. Le CDC prévoit un hash SHA-256 ; la validation (passe Dev) a
montré qu'un hash seul se recalcule par quiconque écrit dans la base.
L'adversaire principal est l'utilisateur lui-même.

## Décision
- Chaque entrée porte `sequence` (1, 2, 3…), `horodatage` UTC (horloge de
  confiance), `type`, `donnees`, `macPrecedent` et `mac`.
- `mac = HMAC-SHA256(cle, JSON canonique {v, seq, ts, type, donnees, prev})`.
  JSON canonique : clés triées, sans espaces, entiers seuls (`double` refusé).
- La clé HMAC est derrière le port `SignataireJournal` : le domaine ne la voit
  jamais. `SignataireHmacSha256` (logiciel) sert aux tests et en attendant
  l'implémentation Keystore / Keychain non exportable (lot 3).
- `RegistreJournal` est la seule porte d'écriture : sérialise les écritures,
  inscrit un lot de façon atomique, refuse un horodatage qui recule.
- Vérification : MAC, chaînage, séquence continue, horodatage croissant,
  invariants d'annulation. Point de contrôle signé pour ne revérifier que la
  fin au démarrage ; un journal plus court que le point de contrôle est
  déclaré tronqué.
- Annulation : entrée de type `annulation` qui cite `sequence_annulee`.
  Interdit : cible inexistante, future, déjà annulée, ou elle-même une
  annulation. Les règles métier (délai de 24 h, R4) sont au moteur (lot 2).
- Données : table `journal` (Drift, schéma v2), déclencheurs SQLite qui
  refusent `UPDATE` et `DELETE`.

## Conséquences
- Une modification directe du fichier (déclencheurs supprimés) est détectée
  au démarrage tant que la clé HMAC n'est pas compromise (testé).
- La suppression des dernières entrées n'est détectée que si le point de
  contrôle est conservé hors de la base (stockage sécurisé) : à brancher au
  lot 3 avec la clé.
