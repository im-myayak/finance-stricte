# 0001 — Workspace pub en trois paquets

Date : 2026-12-09 · Statut : acceptée

## Contexte
Le dossier technique impose trois couches (présentation, domaine, données) et
un domaine en Dart pur, sans Flutter, testé en TDD.

## Décision
Un dépôt unique, [workspace pub](https://dart.dev/tools/pub/workspaces)
natif (Dart ≥ 3.6), sans Melos :

| Dossier | Paquet | Rôle | Dépend de |
|---------|--------|------|-----------|
| `domain/` | `finance_domain` | Règles R1 à R5, types métier. Dart pur. | rien |
| `data/` | `finance_data` | Drift, chiffrement, dépôts. Dart pur. | `domain` |
| `app/` | `finance_stricte` | Écrans Flutter, Riverpod, branchements plateforme. | `domain`, `data` |

`app/` correspond à la couche « présentation » du dossier technique.

`data/` reste aussi en Dart pur : l'accès au Keystore/Keychain passe par
l'interface `CoffreCles`, implémentée dans `app/` avec flutter_secure_storage.
Ses tests tournent avec `dart test`, sans émulateur.

## Conséquences
- Un seul `pubspec.lock`, une seule résolution de versions.
- La CI vérifie qu'aucun import `package:flutter` n'entre dans `domain/`.
- Les `user_defines` des hooks (choix de SQLite3MC) sont déclarés une seule
  fois, dans le `pubspec.yaml` racine.
