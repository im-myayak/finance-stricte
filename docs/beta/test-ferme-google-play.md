# Test fermé Google Play (lot 6)

Compte développeur **personnel** créé après le 13 novembre 2023 : avant de
demander l'accès à la production, il faut un test fermé avec **au moins
12 testeurs inscrits sans interruption pendant au moins 14 jours**
(source : aide Play Console, article 14151465, lu le 2026-12-21). Un
testeur qui se désinscrit puis revient remet son compteur à zéro.

## 0. À décider une seule fois (irréversible)
- [ ] **Identifiant d'application** : aujourd'hui
      `com.yaya.financestricte.finance_stricte`. Il est définitif dès le
      premier envoi. Le changer ensuite = nouvelle app.
- [ ] **Clé d'envoi** : la créer une fois, la sauvegarder hors du
      téléphone et hors du dépôt (gestionnaire de mots de passe + copie
      hors-ligne). Play App Signing garde la clé de signature finale.

## 1. Clé d'envoi et AAB signé
```sh
keytool -genkeypair -v -keystore envoi.jks -alias envoi \
  -keyalg RSA -keysize 4096 -validity 10000
base64 -w0 envoi.jks   # → secret CLE_ENVOI_BASE64
```
Dans GitHub › Settings › Environments, créer l'environnement `beta`
(relecteur requis : soi-même) et ses secrets `CLE_ENVOI_BASE64`,
`CLE_ENVOI_MDP`, `CLE_ENVOI_ALIAS`. Puis Actions › « Bêta (AAB signé) »
› Run workflow : artefacts `aab-beta` et `symboles-dart` (à archiver avec
le numéro de version, pour relire une pile obscurcie avec
`flutter symbolize`).

En local : `app/android/key.properties` (ignoré par git) puis
`tool/construire_android.sh`.

Avant chaque envoi : augmenter `version:` dans `app/pubspec.yaml`
(`0.1.0+1` → `0.1.0+2` : le nombre après `+` doit toujours croître).

## 2. Play Console
- [ ] Créer l'app (nom « Finance stricte », gratuite, application).
- [ ] Contenu de l'app :
  - Politique de confidentialité :
    <https://im-myayak.github.io/finance-stricte/confidentialite.html>
    (`politique-confidentialite.md`).
  - Sécurité des données : **aucune donnée collectée, aucune partagée** ;
    données chiffrées ; suppression = désinstaller l'app (pas de compte).
  - Publicités : non. Accès à l'app : tout est local, aucun identifiant à
    fournir (expliquer le PIN créé au premier lancement).
  - Public cible : 18 ans et plus. Application financière : déclarer
    « gestion de budget personnel », ni prêt, ni paiement, ni crypto.
  - Notifications (Android 13+) : rappels d'échéance la veille.
- [ ] Fiche : textes et liste des captures dans `fiche-play.md` ; icône 512 px,
      bannière 1024×500, au moins 2 captures (téléphone). Captures
      d'écran bloquées par `FLAG_SECURE` : les faire sur un build de
      débogage avec un jeu de données fictif.
- [ ] Test › Test fermé › créer le canal, ajouter une liste d'adresses
      Google (au moins 12, viser 15 pour la marge), envoyer l'AAB,
      pays : Guinée (+ pays des proches à l'étranger).
- [ ] Envoyer à chaque testeur le lien d'inscription web **et** le lien
      Play ; vérifier dans la console qu'ils sont « inscrits ».

## 3. Pendant les 14 jours
- Jour 0 : noter la date où le 12e testeur est inscrit.
- Chaque testeur suit `checklist-manuelle.md` (partie Testeurs) au moins
  une fois, et utilise l'app pour de vrai (revenu, dépenses, un coffre).
- Retours : un seul canal (groupe WhatsApp ou formulaire). Plantage : Plus
  › Journal des plantages › Exporter, puis envoyer le fichier.
- Publier au moins une mise à jour corrigée pendant le test (Google
  regarde l'engagement et les changements).

## 4. Demande d'accès à la production
Tableau de bord › « Demander l'accès à la production ». Trois parties :
recrutement et usage des testeurs, résumé des retours et comment ils ont
été recueillis ; public, valeur de l'app, installations estimées la
1re année ; changements faits après le test et pourquoi l'app est prête.
Réponse en général sous 7 jours. Brouillon des réponses à préparer à
J+12.

## Hors de ce lot
iOS / TestFlight : compte Apple Developer et Mac (ou CI signée) requis,
non disponibles (Q23). Publication = lot 7.
