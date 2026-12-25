# Revue sécurité — lot 0

Date : 2026-12-09 · Référentiel : OWASP MASVS v2 / profil MAS-L2 (MASTG)
Périmètre : PR 1 (workspace, `Gnf`, base chiffrée, clé, CI).

## Constats

| # | Gravité | Catégorie | Constat | Statut |
|---|---------|-----------|---------|--------|
| 1 | Moyenne | STORAGE | Android 12+ : `allowBackup="false"` n'empêche pas le **transfert d'appareil à appareil**. La base (chiffrée) pouvait être copiée. | Corrigé : `data_extraction_rules.xml` exclut tout (cloud et transfert), testé. |
| 2 | Moyenne | CODE (chaîne d'approvisionnement) | Actions GitHub référencées par tag (`@v7`), modifiables par leur auteur. | Corrigé : épinglées par SHA, contrôle en CI. |
| 3 | Faible | CODE | `actions/checkout` laissait le jeton GitHub dans `.git/config` pour les étapes suivantes. | Corrigé : `persist-credentials: false`. |
| 4 | Faible | STORAGE | iOS : le fichier de base est inclus dans la sauvegarde iCloud/iTunes. Il est chiffré et la clé reste sur l'appareil (`this_device`), donc illisible ailleurs, mais rien ne justifie de l'exporter. | Corrigé au lot 3 : `isExcludedFromBackup` posé à chaque ouverture (voir revue-lot3.md). |
| 5 | Faible | CRYPTO | La clé circule en `String` vers l'isolat Drift et reste en mémoire le temps de la session (les `String` Dart ne s'effacent pas). | Accepté : limite de la plateforme ; la base reste ouverte de toute façon. |
| 6 | Info | PLATFORM | Pas encore de `FLAG_SECURE` (captures d'écran, aperçu dans les apps récentes). | Corrigé au lot 3. |
| 7 | Info | RESILIENCE | Pas d’obfuscation (`--obfuscate --split-debug-info`) ni de détection root/jailbreak (Q21). | Corrigé au lot 6 (ADR 0015, audit-masvs-l2.md). |

## Points vérifiés sans constat

- **Injection dans `PRAGMA key`** : la clé est validée par `^[0-9a-f]{64}$` avant
  interpolation, aucune entrée utilisateur.
- **Repli en clair** : si SQLite3MC n'est pas chargé, l'ouverture est refusée
  (`ChiffrementIndisponible`), testé.
- **Chiffrement effectif** : tests sur le vrai binaire — pas d'en-tête SQLite,
  aucun texte en clair dans le fichier, mauvaise clé et SQLite sans clé refusés,
  schéma SQLCipher v4.
- **Aléa** : `Random.secure()` (CSPRNG du système), 256 bits.
- **Perte de clé** : `resetOnError: false` sur Android ; une clé illisible n'est
  jamais écrasée.
- **Fuites dans les journaux** : `Gnf`, `CleBase` et les exceptions ont un
  `toString()` opaque (testé) ; aucune sortie console dans `lib/` (vérifié en CI).
  L'écran d'erreur n'affiche aucun détail technique (testé).
- **Réseau** : aucune permission `INTERNET` en release, pas de trafic en clair.
- **Binaires natifs** : téléchargés par le hook `sqlite3` et vérifiés par sha256.
- **Secrets dans le dépôt** : gitleaks sur tout l'historique, aucun.
- **CVE des dépendances** : OSV-Scanner sur `pubspec.lock` en CI (PR, `main`,
  chaque lundi). Dependabot pour pub et les actions.

## Contrôles automatiques ajoutés

| Workflow | Job | Bloquant |
|----------|-----|----------|
| CI | aucune sortie console dans `lib/` | oui |
| Sécurité | gitleaks (historique complet, binaire vérifié par sha256) | oui |
| Sécurité | OSV-Scanner (`pubspec.lock`, binaire vérifié par sha256) | oui |
| Sécurité | réglages plateforme : sauvegarde, transfert, cleartext, INTERNET, activités exportées, options Keystore/Keychain | oui |
| Sécurité | actions épinglées par SHA | oui |
| Dependabot | mises à jour pub et actions, hebdomadaires | — |

MobSF sur l'APK/IPA reste prévu au lot 6 (il faut un build release signé).
