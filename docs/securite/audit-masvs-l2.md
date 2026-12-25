# Audit OWASP MASVS v2 — profil MAS-L2 (lot 6)

Date : 2026-12-21 · Référentiel : MASVS v2.1, profils MASTG (MAS-L2 ;
RESILIENCE partiel au titre de Q21) · Périmètre : branche
`lot-6-durcissement-beta` (lots 0 à 6), Android et iOS. La version web a
ses propres limites (ADR 0012) et n'est pas dans le périmètre bêta.

Statuts : ✅ conforme (preuve automatique) · 🟡 conforme, preuve manuelle
sur appareil à faire avant l'envoi · ⚠️ écart accepté · ➖ sans objet.

## Grille

| Contrôle | Statut | Preuve |
|---|---|---|
| **STORAGE-1** données sensibles stockées de façon sûre | ✅ | Base SQLite3MC (AES-256, mode SQLCipher), clé 256 bits dans Keystore / Keychain `this_device` (ADR 0003, 0005) ; tests du vrai binaire (`data/test`). Sauvegarde AES-256-GCM + Argon2id (revue lot 3). |
| **STORAGE-2** pas de fuite de données sensibles | ✅ / ⚠️ | Aucune sortie console en `lib/` (CI `verifier_journaux.sh`) ; **lot 6 n° 1** corrigé (console Flutter) ; `android.util.Log` retiré par R8 ; sauvegardes système, transfert d'appareil et iCloud exclus (tests `securite_plateforme_test.dart`) ; `FLAG_SECURE` et voile iOS. ⚠️ notification de rappel avec nom et montant, choix de Yaya (ADR 0014), visibilité privée Android. |
| **CRYPTO-1** cryptographie forte et à jour | ✅ | AES-256 (SQLCipher), AES-256-GCM, HMAC-SHA256 (journal), Argon2id (PIN, sauvegarde), TOTP SHA-1 RFC 6238 (interop. applications d'authentification) ; vecteurs de référence testés. |
| **CRYPTO-2** gestion des clés | ✅ / ⚠️ | Clés générées par CSPRNG, jamais écrites en clair hors Keystore / Keychain. ⚠️ clé HMAC dans la sauvegarde (revue lot 3 n° 3, ADR 0010). |
| **AUTH-1** authentification sûre | ➖ | Pas de serveur ni de compte distant. |
| **AUTH-2** authentification locale sûre | ✅ / 🟡 | PIN Argon2id, attente progressive, biométrie liée à une clé (`biometryCurrentSet`, biométrie forte) ; 🟡 invalidation après nouvel enrôlement à vérifier sur appareil (revue lot 3 n° 8). |
| **AUTH-3** opérations sensibles sécurisées en plus | ✅ | R4 : code TOTP à usage unique ou urgence trimestrielle, motif obligatoire, inscrit au journal chaîné ; horloge de confiance (Q19) ; **Q21** (ce lot). |
| **NETWORK-1** trafic sécurisé | ✅ | HTTPS seulement, trafic en clair interdit, autorités du système seulement (`network_security_config.xml`, testé). |
| **NETWORK-2** identité des points d'accès | ⚠️ | Pas d'épinglage : seul appel réseau = `HEAD` d'heure (ADR 0011), aucune donnée envoyée ; un faux serveur ne peut que fausser l'heure, et l'écart bloque R3 / R4 (refus par défaut). |
| **PLATFORM-1** IPC sûrs | ✅ | Une seule activité exportée (lanceur), récepteurs de notification non exportés (testé) ; canal `finance_stricte/securite` interne au processus. |
| **PLATFORM-2** WebViews sûres | ➖ | Aucune WebView. |
| **PLATFORM-3** interface sûre | ✅ | `FLAG_SECURE`, voile natif iOS, champs secrets sans autocorrection ni suggestions, aucun montant dans les messages d'erreur. |
| **CODE-1** plateforme à jour | ✅ | `targetSdk` Flutter 3.50 (exigence Play), compileSdk 37 ; iOS compilé en CI (lot 6). |
| **CODE-2** mises à jour | ⚠️ | Pas de serveur pour imposer une version ; les mises à jour passent par le store. |
| **CODE-3** dépendances sans faille connue | ✅ | OSV-Scanner sur `pubspec.lock` et les actions, chaque semaine et à chaque PR ; Dependabot ; actions épinglées par SHA. |
| **CODE-4** entrées validées | ✅ | Montants `int64` bornés, `PRAGMA key` validée, fichiers de sauvegarde bornés et authentifiés, rapports de plantage relus et remasqués (testé). |
| **RESILIENCE-1** intégrité de la plateforme | ✅ partiel (Q21) | `SondeRoot.kt`, `SondeJailbreak` ; politique par défaut `bloquerUrgence` (ADR 0015) ; 🟡 à vérifier sur un téléphone rooté (Magisk) et un téléphone sain. |
| **RESILIENCE-2** anti-falsification | ⚠️ | Hors V1 (Q21). La signature Play protège la distribution. |
| **RESILIENCE-3** anti-analyse statique | ✅ | R8 + Dart obscurci (`--obfuscate --split-debug-info`). |
| **RESILIENCE-4** anti-analyse dynamique | ✅ partiel | Frida / Xposed / Substrate chargés détectés par la sonde ; pas d'anti-débogage (Q21). |
| **PRIVACY-1** collecte minimale | ✅ | Aucune donnée collectée ni envoyée ; pas d'analytics, pas d'outil de crash (Q22). |
| **PRIVACY-2** pas d'identification | ✅ | Aucun identifiant publicitaire ni appareil lu. |
| **PRIVACY-3** transparence | 🟡 | Politique de confidentialité rédigée (`docs/beta/politique-confidentialite.md`) ; à publier à une URL (GitHub Pages) avant l'envoi. |
| **PRIVACY-4** contrôle par l'utilisateur | ✅ | Export (sauvegarde, plantages) toujours à l'initiative de l'utilisateur ; journal des plantages vidable. |

## Constats du lot 6

| # | Gravité | Catégorie | Constat | Statut |
|---|---------|-----------|---------|--------|
| 1 | Moyenne | STORAGE-2 | En version publiée, la gestion d'erreur par défaut de Flutter écrit le message de l'exception dans logcat / la console système : un montant ou un nom saisi pouvait y finir. | Corrigé : `installerCapturePlantages` ne présente l'erreur qu'en débogage (testé). |
| 2 | Moyenne | CODE / distribution | La version publiée était signée avec la clé de débogage (gabarit Flutter). | Corrigé : clé d'envoi hors dépôt, sinon paquet non signé (testé). |
| 3 | Faible | RESILIENCE-1 | Aucune détection root / jailbreak : l'urgence R4 se forgeait facilement sur un téléphone rooté. | Corrigé (Q21, ADR 0015). |
| 4 | Faible | RESILIENCE-3 | Code non obscurci. | Corrigé : R8 + `--obfuscate`. |
| 5 | Info | PLATFORM | Swift jamais compilé (revue lot 3 n° 7). | Corrigé : job iOS sur macos-latest. |
| 6 | Info | Q22 | Une pile obscurcie ne se lit qu'avec les symboles de la version. | Accepté : symboles gardés 90 jours en artefact de `beta.yml` ; à archiver pour chaque envoi. |

Aucune faille critique ou élevée ouverte.

## Scan MobSF
Job « Scan MobSF (APK publié) » de `securite.yml`, rapport en artefact,
classes d'origine retrouvées par le mapping R8. Premier scan (2026-12-21) :
score 52, trois constats « high », tous acceptés dans
`tool/mobsf_acceptes.txt` (le job échoue sur tout nouveau « high ») :

| # | Constat MobSF | Analyse | Statut |
|---|---|---|---|
| 1 | Missing Code Signing certificate | APK de CI non signé par choix : seule `beta.yml` signe avec la clé d'envoi. | Accepté |
| 2 | Installable sur Android 7.0 (minSdk 24) | Choix produit : téléphones d'entrée de gamme (CDC). Les secrets restent dans le Keystore matériel, la base est chiffrée. Relever à 29 (Android 10) ferme les vieux téléphones. | Accepté, à revoir avant le lot 7 |
| 3 | AES/CBC + PKCS7 | Unique source : `androidx.biometric.CryptoObjectUtils` (fusionné par R8 dans `h90`), clé « fausse » qui ne chiffre aucune donnée et sert à exiger la biométrie forte. Le code de l'app n'utilise que GCM, SQLCipher (CBC + HMAC, chiffrer puis authentifier) et HMAC. | Accepté (faux positif) |

Avertissements relus : confiance aux autorités du système (voulu,
NETWORK-1) ; `ProfileInstallReceiver` protégé par `DUMP` (androidx, outil
adb) ; « Random non sûr », « fichier temporaire », « stockage externe »,
« secrets en dur », « demande de root » : motifs génériques des
bibliothèques et de la sonde Q21 (chaînes `su`, `magisk`) ; l'app n'utilise
que `Random.secure()` et le bac à sable.

## Tests MASTG manuels avant l'envoi
Voir `docs/beta/checklist-manuelle.md` (section Sécurité).
