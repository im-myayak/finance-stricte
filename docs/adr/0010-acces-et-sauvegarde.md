# 0010 — Accès (PIN, biométrie) et sauvegarde chiffrée

Date : 2026-12-09 · Statut : acceptée

## Contexte
US-01 : PIN 6 chiffres obligatoire, biométrie en option, verrouillage après
60 s en arrière-plan, 5 échecs puis attente croissante, écran masqué dans le
sélecteur d'apps. US-10 : export chiffré par mot de passe, restauration sur un
autre téléphone. Q16 (PIN oublié) et Q17 (vieille sauvegarde).

## Décision

### Accès (`ServiceAcces`, domaine)
- PIN : 6 chiffres ; refusés : motifs répétés (111111, 121212, 123123) et
  suites (123456, 654321). Stocké comme `paramètres$sel$Argon2id(PIN, sel)`
  (19 Mio, 2 passes, OWASP) dans le Keystore / Keychain.
- Échecs : compteur dans le coffre, incrémenté **avant** le calcul. Au 5e
  échec, 30 s d'attente, doublée à chaque échec suivant, plafonnée à 1 h.
  Pendant l'attente, aucun PIN n'est testé. Reculer l'heure ne raccourcit
  pas l'attente (`HorlogeDeConfiance.instantMinimal`). Pas d'effacement
  automatique : il détruirait le journal.
- Biométrie : jeton aléatoire de 256 bits rangé derrière une clé
  Keystore / Keychain qui exige la biométrie à chaque lecture
  (flutter_secure_storage 11 : `AndroidOptions.biometric`, biométrie forte,
  `requireBiometricsPerOperation` ; iOS `biometryCurrentSet`,
  `passcode`). Le coffre ne garde que l'empreinte SHA-256 du jeton. Un
  succès biométrique lève l'attente (la biométrie ne se force pas).
- Verrouillage : minuterie monotone (indépendante de l'heure du téléphone),
  60 s hors du premier plan. L'écran de code se pose par-dessus l'app, qui
  n'est ni peinte ni lue par l'accessibilité pendant ce temps.
- Écran masqué : voile Flutter dès `inactive`, `FLAG_SECURE` sur Android
  (aussi : captures interdites), voile natif iOS sur
  `UIScene.willDeactivateNotification`.
- Q16 : `ReinitialiserPin(code)` passe par le moteur : code TOTP de la
  personne de confiance active, usage unique, inscrit au journal. L'entrée
  sert de preuve, une seule fois, à `ServiceAcces.reinitialiserPin`. Sans
  personne de confiance : effacement des données (saisir « EFFACER »), puis
  restauration. Le quota d'urgence, les codes consommés, les secrets TOTP et
  l'horloge survivent à l'effacement.

### Journal (complète ADR 0007)
- Clé HMAC : 256 bits dans le Keystore / Keychain (`cle_journal_v1`),
  jamais régénérée si illisible.
- Point de contrôle signé mémorisé dans le coffre après chaque inscription.
  À l'ouverture, le moteur revérifie **tout** le journal (il le relit de
  toute façon pour la projection) et exige l'entrée du point de contrôle :
  une troncature est détectée.

### Sauvegarde (`ServiceSauvegarde`, données)
- Enveloppe : `FSTRICTE` | version | paramètres Argon2id | sel 16 | nonce 12
  | AES-256-GCM. Clé = Argon2id(mot de passe, sel), 64 Mio, 3 passes.
  L'en-tête est la donnée associée. À la lecture, paramètres bornés
  (≤ 256 Mio, ≤ 10 passes) et taille ≤ 64 Mio.
- Mot de passe : 12 caractères minimum (attaque hors-ligne sans limite).
- Contenu : journal complet, clé HMAC, point de contrôle. Le journal est
  revérifié en entier à la lecture, puis après écriture dans la nouvelle
  base. Pas de PIN ni de secret TOTP dans la sauvegarde.
- Restauration : nouvelle base écrite à côté, clé et point de contrôle
  posés « en attente », puis échange des fichiers ; reprise au démarrage si
  l'app est tuée. Trace `sauvegarde_restauree` au journal.
- Q17 : la restauration ne touche ni au quota d'urgence, ni aux derniers
  codes consommés, ni à l'horloge (coffre du téléphone).

## Conséquences
- **Limite sans serveur** : la clé HMAC voyage dans la sauvegarde (sinon le
  journal serait invérifiable sur un autre téléphone, US-10). Qui connaît le
  mot de passe et sait lire le format peut forger un journal. Sur le même
  téléphone, Q17 limite l'effet (quota et codes restent comptés) ; sur un
  téléphone neuf, ces copies n'existent pas. Inévitable sans tiers de
  confiance (V2 : serveur).
- Les secrets TOTP restent sur le téléphone : après une restauration sur un
  autre téléphone, la personne de confiance doit être réenrôlée par la voie
  « remplacement sans l'ancienne » (Q13 : urgence consommée + 30 jours). La
  mettre dans la sauvegarde permettrait à l'utilisateur de générer lui-même
  les codes, donc de contourner R4.
- Le comportement exact de l'invite biométrique (CryptoObject, invalidation
  à l'enrôlement d'un nouveau doigt) est à vérifier sur appareil réel
  (checklist manuelle).
