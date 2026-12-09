# 0006 — Intégration continue

Date : 2026-12-09 · Statut : acceptée

## Décision
GitHub Actions (`.github/workflows/ci.yml`), sur chaque PR et sur `main`,
Flutter épinglé (3.50.2) :

| Job | Vérifie |
|-----|---------|
| Analyse statique | `dart format`, code Drift généré à jour, `flutter analyze --fatal-infos` |
| Domaine | aucun import Flutter, tests, **couverture ≥ 90 %** (bloquant) |
| Données | tests sur le vrai binaire SQLite3MC, couverture ≥ 80 % hors `*.g.dart` |
| Application | tests de widgets |
| Build Android | `flutter build apk --debug` |

Workflow `Sécurité` (`.github/workflows/securite.yml`), sur PR, `main` et
chaque lundi : gitleaks (secrets, tout l'historique), OSV-Scanner (CVE de
`pubspec.lock`), tests des réglages plateforme, actions épinglées par SHA.
Dependabot propose les mises à jour pub et actions. Détail :
`docs/securite/revue-lot0.md`.

Le seuil est vérifié par `tool/verifier_couverture.dart` (pas de service
externe : aucune donnée ne sort du dépôt).

## Conséquences
- Pas de build iOS en CI pour l'instant (pas de Mac, décision Q23). Un job
  `macos-latest` sera ajouté avant le lot 6.
- MobSF arrive au lot 6 (durcissement), sur un build release signé.
