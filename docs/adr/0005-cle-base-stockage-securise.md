# 0005 — Clé de la base dans le Keystore / Keychain

Date : 2026-12-09 · Statut : acceptée

## Contexte
Le CDC : « la clé de la base ne quitte jamais le coffre du téléphone »
(flutter_secure_storage).

## Décision
- `GestionnaireCleBase` (`data/`) : au premier lancement, 32 octets tirés de
  `Random.secure()`, stockés en hexadécimal sous `cle_base_v1`. Ensuite, relue
  à chaque ouverture.
- Une valeur stockée illisible lève `CleBaseCorrompue` et n'est **jamais
  écrasée** : régénérer une clé rendrait la base illisible pour toujours.
- `CleBase.toString()` est opaque, les octets sont non modifiables.
- `CoffreClesSecurise` (`app/`) configure flutter_secure_storage 11 :
  - Android : `resetOnError: false`. La valeur par défaut (`true`) efface tout
    le stockage à la moindre erreur de lecture, donc la clé, donc les données ;
  - iOS : `first_unlock_this_device`, `synchronizable: false` (ni iCloud, ni
    restauration sur un autre appareil).
- Android : `android:allowBackup="false"` et `dataExtractionRules` qui
  exclut tout (Android 12+ ignore `allowBackup` pour le transfert d'appareil
  à appareil). La sauvegarde
  passera par l'export chiffré du lot 3, pas par la sauvegarde système.
- Riverpod 3 réessaie par défaut un provider en erreur ; c'est désactivé pour
  `baseFinanceProvider` : une clé refusée ne se corrige pas en réessayant.

## Conséquences
- Changer de téléphone ou réinstaller = nouvelle clé : les données ne se
  récupèrent que par la sauvegarde chiffrée (lot 3, décisions Q16 et Q17).
- Liaison de la clé à la biométrie : à décider au lot 3 avec `local_auth`.
