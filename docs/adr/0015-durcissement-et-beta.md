# 0015 — Durcissement et bêta (lot 6)

Date : 2026-12-21 · Statut : proposée (politique Q21 `bloquerUrgence` validée par Yaya le 2026-12-21)

## Contexte
Lot 6 « Durcissement » du CDC : audit OWASP MASVS (profil MAS-L2, MASTG),
bêta sur Android avant publication. Décisions déjà prises : Q21 détection
root / jailbreak seulement (pas de MAS-R complet), qui avertit ou bloque
les déblocages R4 ; Q22 aucun outil de crash, plantages journalisés
localement sans montants, exportables à la main ; Q23 pas de Mac.

## Décision

### Q21 — téléphone rooté ou jailbreaké
- Domaine : port `SondeIntegrite` et `PolitiqueAppareilCompromis`
  (`avertir`, `bloquerUrgence`, `bloquerTout`) passés au moteur. Le
  décideur ferme la voie d'urgence (y compris le remplacement Q13) ou toute
  voie selon la politique ; un déblocage accordé sur un téléphone suspect
  porte `appareil_compromis: true` dans son entrée de journal (R5).
- Politique par défaut : **`bloquerUrgence`**. L'urgence est la voie que le
  root contourne seul (quota dans le Keystore, horloge) ; la personne de
  confiance exige encore un code venu d'un autre téléphone, et l'argent
  des coffres n'est pas bloqué à vie.
- Une sonde en échec compte comme un indice (refus par défaut).
- Sondes natives, sans bibliothèque tierce ni réseau : `SondeRoot.kt`
  (binaires su / Magisk / KernelSU, applications de root déclarées dans
  `<queries>`, clés de test, `/system` en écriture, Frida / Xposed dans
  `/proc/self/maps`) et `SondeJailbreak` (chemins Cydia / Sileo / rootless,
  écriture hors bac à sable, bibliothèques d'injection chargées). Le
  simulateur iOS n'est pas sondé.
- Limite assumée : contournable (Magisk DenyList, Shamiko, hooks). Ce
  n'est pas une protection, c'est un garde-fou contre l'auto-contournement
  facile de R4.

### Q22 — plantages
- Domaine : `RapportPlantage` (type, message masqué, pile réduite) et
  `JournalPlantages` (20 derniers, une ligne JSON chacun). Masqués : tout
  chiffre, tout texte entre guillemets ou chevrons, message limité à
  300 caractères. Pile : seulement « fonction (fichier:ligne:colonne) », ou
  en version obscurcie les adresses et l'en-tête utiles à
  `flutter symbolize`.
- App : `FlutterError.onError` et `PlatformDispatcher.onError` consignent
  et **n'écrivent plus rien dans la console en version publiée** (la sortie
  par défaut de Flutter passe le message de l'erreur à logcat).
  Fichier `plantages.jsonl` dans le dossier de support (exclu des
  sauvegardes Android et d'iCloud). Écran Plus › Journal des plantages :
  exporter (fichier texte choisi par l'utilisateur) ou vider.
- Ce n'est pas le journal R5 : rien de financier, il peut être vidé.

### Version publiée
- Android : R8 (`isMinifyEnabled`, `isShrinkResources`), Dart obscurci
  (`--obfuscate --split-debug-info`, symboles gardés en artefact CI),
  `android.util.Log` retiré par R8. Signature par la clé d'envoi lue dans
  `key.properties` (hors dépôt) ; sans elle, paquet non signé, jamais de
  clé de débogage. Libellé « Finance stricte ».
- CI : job AAB publié (non signé) à chaque PR ; job iOS sans signature sur
  `macos-latest` (le Swift est enfin compilé) ; scan MobSF de l'APK publié
  dans `securite.yml` (échec sur faille « high » non acceptée) ; workflow
  manuel `beta.yml` qui signe l'AAB depuis les secrets de l'environnement
  `beta`.

## Conséquences
- iOS : pas de TestFlight tant qu'il n'y a pas de compte Apple Developer
  (99 USD / an) ; la bêta du lot 6 est Android seulement.
- L'identifiant d'application `com.yaya.financestricte.finance_stricte`
  devient définitif au premier envoi dans la Play Console.
