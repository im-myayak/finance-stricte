# 0003 — Base chiffrée : SQLite3MultipleCiphers en mode SQLCipher

Date : 2026-12-09 · Statut : acceptée (décision Q20 de Yaya)

## Contexte
Le dossier technique prévoit « Drift + SQLCipher ». Le paquet
`sqlcipher_flutter_libs` est en fin de vie ; depuis `sqlite3` 3.x, les
binaires sont fournis par des *build hooks* et Drift recommande
SQLite3MultipleCiphers (SQLite3MC).

**Écart avec le CDC** : on n'utilise pas la bibliothèque SQLCipher de Zetetic,
mais SQLite3MC configuré avec le schéma SQLCipher. Le format sur disque et
l'algorithme sont ceux de SQLCipher v4 ; l'objectif du CDC (AES-256) est tenu.

## Décision
- `pubspec.yaml` racine : `hooks.user_defines.sqlite3.source: sqlite3mc`.
  Les binaires viennent des releases GitHub de `sqlite3.dart`, vérifiés par
  sha256 (attestations SLSA disponibles).
- À chaque connexion (`configurerConnexion`) :
  1. vérifier que `sqlite3mc_version()` existe (sur une base mémoire), sinon
     `ChiffrementIndisponible` : on **refuse d'ouvrir** plutôt que d'écrire en
     clair si Dart retombe sur le SQLite du système ;
  2. `PRAGMA cipher = 'sqlcipher'` puis `PRAGMA legacy = 4` : SQLCipher v4,
     AES-256-CBC + HMAC-SHA512 par page ;
  3. `PRAGMA key = "x'<64 hex>'"` : clé brute de 256 bits. Pas de PBKDF2,
     inutile pour une clé déjà aléatoire (ADR 0005) et coûteux au démarrage
     sur un téléphone d'entrée de gamme ;
  4. lecture de `sqlite_master` pour échouer tout de suite si la clé est
     fausse ;
  5. `foreign_keys = ON`, `secure_delete = ON`.
- Ouverture dans un isolat d'arrière-plan (`NativeDatabase.createInBackground`).

## Conséquences
- Tests (`data/test/base_chiffree_test.dart`) : écriture/relecture, en-tête
  « SQLite format 3 » absent, texte en clair introuvable dans le fichier,
  mauvaise clé refusée, SQLite sans clé refusé, schéma `sqlcipher` v4.
- Le chiffrement de la base ne remplace pas le verrouillage de l'app (PIN,
  biométrie : lot 3).
