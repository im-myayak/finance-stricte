# Revue sécurité — lot 3

Date : 2026-12-09 · Référentiel : OWASP MASVS v2 / profil MAS-L2 (MASTG)
Périmètre : accès (PIN, biométrie, verrouillage, écran masqué), PIN oublié
(Q16), sauvegarde et restauration (US-10, Q17), clé HMAC et point de
contrôle, heure réseau (Q19).

## Constats

| # | Gravité | Catégorie | Constat | Statut |
|---|---------|-----------|---------|--------|
| 1 | Élevée | STORAGE / R5 | Vérification incrémentale du journal : le contenu de l'entrée du point de contrôle n'était pas revérifié, et une entrée antérieure modifiée (MAC conservé) passait inaperçue alors que la projection rejoue tout le journal. | Corrigé : MAC de l'ancre revérifié ; le moteur revérifie tout le journal à l'ouverture (testé). |
| 2 | Moyenne | STORAGE / R5 | Point de contrôle non conservé hors de la base : suppression des dernières entrées indétectable. | Corrigé : point de contrôle signé dans le Keystore / Keychain après chaque inscription ; journal tronqué refusé (testé). |
| 3 | Moyenne | CRYPTO | La clé HMAC voyage dans la sauvegarde (nécessaire à US-10). Qui connaît le mot de passe peut forger un journal ; sur un téléphone neuf, les copies Q17 n'existent pas. | Accepté : limite sans serveur (ADR 0010). Atténué sur le même téléphone par Q17. |
| 4 | Faible | AUTH | Le PIN est une barrière logicielle : la clé de la base n'en dérive pas. Avec le root, l'empreinte Argon2id se lit et 10⁶ codes se testent hors-ligne. | Accepté : Q21 (pas de MAS-R complet en V1). Argon2id 19 Mio ralentit l'attaque. |
| 5 | Faible | AUTH | Hors-ligne, avancer l'heure raccourcit l'attente après 5 échecs. Reculer l'heure est sans effet. | Accepté : même limite que Q19. |
| 6 | Faible | CRYPTO | Mot de passe de sauvegarde et PIN en `String` Dart, non effaçables en mémoire. | Accepté : limite de la plateforme (cf. lot 0 n° 5). |
| 7 | Info | PLATFORM | Code Swift (exclusion iCloud, voile natif) non compilé en CI : pas de runner macOS. | Ouvert : à compiler dès qu'un Mac ou un runner macOS est disponible (Q23). |
| 8 | Info | AUTH | Comportement réel de l'invite biométrique (CryptoObject, invalidation après enrôlement d'un nouveau doigt / visage) non vérifiable en CI. | Ouvert : checklist manuelle sur appareil. |

## Points vérifiés sans constat

- **PIN** : jamais stocké en clair (empreinte Argon2id + sel 128 bits), comparaison
  à temps constant, échec compté avant le calcul (tuer l'app ne donne pas d'essai
  gratuit), paramètres inconnus = refus. Codes triviaux refusés.
- **Attente** : 30 s au 5e échec, doublée, max 1 h ; état dans le coffre, survit au
  redémarrage ; aucun PIN testé pendant l'attente (testé).
- **Biométrie** : liée à une clé Keystore / Keychain (lecture impossible sans
  authentification biométrique), biométrie forte seulement sur Android,
  `biometryCurrentSet` sur iOS ; le coffre ne garde que l'empreinte du jeton.
- **Verrouillage** : minuterie monotone, insensible à l'heure du téléphone (testé) ;
  contenu non peint ni lu par l'accessibilité quand verrouillé.
- **Écran masqué** : `FLAG_SECURE` (Android), voile natif (iOS), voile Flutter.
- **Q16** : code TOTP à usage unique, inscrit au journal ; la preuve ne sert qu'une
  fois (testé). L'effacement conserve quota, codes consommés et horloge (testé).
- **Sauvegarde** : AES-256-GCM, en-tête en donnée associée (un octet modifié = refus,
  testé), sel et nonce aléatoires par fichier, Argon2id 64 Mio / 3 passes, vecteur de
  référence Argon2id testé. Fichier piégé : taille et paramètres bornés (testé).
  Journal revérifié en entier à la lecture et après écriture ; contenu forgé avec le
  bon mot de passe mais sans la clé HMAC refusé (testé). Pas de PIN ni de secret
  TOTP dans la sauvegarde.
- **Restauration** : reprise sur incident testée ; Q17 testé (quota, codes, horloge
  intacts).
- **Réseau** : HTTPS seulement, autorités du système seulement, aucune donnée
  personnelle envoyée (testé sur serveur local) ; trafic en clair interdit.
- **iCloud** : base exclue de la sauvegarde iOS (`isExcludedFromBackup`).
- **Fuites** : aucune sortie console (CI) ; champs de mot de passe sans
  autocorrection ni suggestions ; messages d'erreur génériques (testé).

## Contrôles automatiques ajoutés

`app/test/securite_plateforme_test.dart` (job « Réglages de sécurité ») vérifie
désormais aussi : configuration réseau, `FLAG_SECURE`, permission biométrie,
options biométriques Android / iOS, exclusion iCloud, voile natif iOS, usage de
Face ID déclaré.
