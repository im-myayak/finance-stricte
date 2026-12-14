# 0012 — Version web (navigateur, GitHub Pages)

Date : 2026-12-14 · Statut : proposée (deux points attendent Yaya, voir
« Écarts au CDC »)

## Contexte
Yaya veut une version web responsive, déployable sur GitHub Pages, en plus
d'Android et iOS. Le CDC et les ADR 0003, 0005, 0010 et 0011 supposent un
téléphone : Keystore / Keychain, SQLite3MC natif, isolats, `dart:io`.
GitHub Pages ne sert que des fichiers statiques et ne pose aucun en-tête
(ni CSP, ni COOP/COEP, ni `frame-ancestors`).

## Décision

### Compilation : WebAssembly seulement
- `flutter build web --wasm`. Les montants sont des `int` 64 bits (ADR
  0002) ; en JavaScript, `int` est un double (53 bits exacts) : la sortie
  JavaScript est **retirée** et l'amorce (`web/flutter_bootstrap.js`) refuse
  de démarrer sans WasmGC, avec un message.
- Navigateurs : Chrome / Edge 119+, Firefox 120+, Safari 18.2+ (iOS 18.2+).
- `Gnf._max` n'est plus un littéral (dart2js refusait de compiler le paquet).

### Base chiffrée : `sqlite3mc.wasm` + IndexedDB
- `EmplacementBase` (données) abstrait l'endroit de la base : fichier
  (`EmplacementFichier`) ou navigateur (`EmplacementNavigateur`).
- Navigateur : SQLite3MultipleCiphers compilé en WebAssembly, publié par
  sqlite3.dart (même version que le paquet, **SHA-256 épinglé** dans
  `tool/construire_web.sh`). Pages stockées dans IndexedDB
  (`IndexedDbFileSystem`), ouverture dans la page, sans worker (pas de
  COOP/COEP sur Pages). Écriture dans IndexedDB attendue après chaque
  instruction.
- **Schéma : ChaCha20-Poly1305**, le seul compilé dans ce binaire
  (SQLCipher y est désactivé). Écart à Q20, voir plus bas.
- Le chiffrement passe par la VFS `multipleciphers-<nom>` ; sinon
  `PRAGMA key` est refusé. Vérifié : aucun en-tête SQLite ni texte en clair
  dans IndexedDB (essai Chrome).
- Restauration (ADR 0010) : deux bases `finance-a` / `finance-b`, la
  principale désignée dans le coffre. IndexedDB ne renomme pas : promouvoir =
  effacer la principale, puis changer la désignation (reprise possible à
  chaque étape).

### Coffre (remplace le Keystore / Keychain)
- `CoffreClesNavigateur` : clé AES-256-GCM WebCrypto **non exportable**
  rangée dans IndexedDB ; chaque valeur chiffrée sous cette clé, son nom en
  donnée associée. Valeur illisible = erreur, jamais `null` (sinon la clé de
  la base serait régénérée, comme `resetOnError: false` sur Android).
- `navigator.storage.persist()` demandé au démarrage.

### Heure réseau (Q19, ADR 0011)
- Un navigateur ne peut pas lire l'en-tête `Date` d'un autre site (CORS).
  `HeureReseauMemeOrigine` : `HEAD version.json` sur l'origine de l'app
  (Pages, HTTPS), `cache: no-store` ; le service worker laisse passer. Aucun
  tiers ne voit les contrôles.

### Accès (ADR 0010)
- PIN : identique (Argon2id 19 Mio, attente croissante). Sur ordinateur, le
  pavé lit aussi les touches physiques 0–9 et Retour arrière (événements
  bruts, pas de champ texte ni de méthode de saisie).
- Pas d'isolat sur le web : Argon2id tourne sur le fil principal, **sans
  réduire les paramètres**. Mesuré : ~7 s pour vérifier une sauvegarde
  (64 Mio, 3 passes), écran figé pendant ce temps.
- Biométrie : indisponible (pas de clé matérielle liée à la biométrie).
- Écran masqué et verrouillage 60 s : `visibilitychange` → cycle de vie
  Flutter, même code. Pas d'équivalent à `FLAG_SECURE` (captures possibles).

### Règle R4 sur le web : voie d'urgence fermée (recommandée, en attente)
- Rien n'empêche, dans un navigateur, de copier les données du site puis de
  les remettre (retour en arrière) : le quota d'urgence (Q9) et sa copie
  hors base (Q17) seraient remis à zéro. Sur téléphone, le Keystore l'empêche.
- `MoteurRegles(urgenceAutorisee: false)` : refus `urgenceIndisponible`,
  `urgencePossible` faux ; seule la personne de confiance débloque (son code
  TOTP vaut 30 s, un retour en arrière ne le rejoue pas). Q13 sans l'ancienne
  personne (qui consomme l'urgence) : refusé aussi sur le web.

### PWA et sécurité de la page
- `web/sw.js` : cache de la version (`ressources.json`), hors ligne ; la
  variante du moteur graphique réellement chargée est gardée (pas les
  ~29 Mo de `canvaskit/`). Nouvelle version active une fois les onglets
  fermés.
- CSP en `<meta>` : tout depuis l'origine, `'wasm-unsafe-eval'` (requis
  pour WebAssembly), pas d'`unsafe-eval`, aucun hôte externe. Ressources
  graphiques embarquées (`--no-web-resources-cdn`), touche « ⌫ » remplacée
  par une icône (sinon police téléchargée chez Google).
- `garde.js` refuse l'affichage dans un cadre (pas de `frame-ancestors`).
- Mise en page : classes de largeur Material 3 (600 / 1024 px),
  `CadreAdaptatif` (barre en bas, rail, rail déployé) pour le lot 4,
  `ColonneLecture` pour les formulaires.

### Déploiement
- `.github/workflows/pages.yml` : build et publication à chaque fusion sur
  `main` ; job `web` dans la CI des PR.

## Écarts au CDC (à valider par Yaya)
1. **R4 / Q9 / Q17** : urgence fermée sur le web (recommandé), ou ouverte
   avec la limite documentée.
2. **Q20** : ChaCha20-Poly1305 au lieu de SQLCipher sur le web (même niveau,
   bases jamais échangées : la sauvegarde a son propre format AES-GCM), ou
   compiler notre propre `sqlite3mc.wasm` avec SQLCipher.
3. CDC « la clé ne quitte jamais le coffre du téléphone » : sur le web, la
   clé est non exportable mais utilisable par tout script de l'origine. La
   CSP limite les scripts à ceux de l'app.

## Conséquences
- Audit : OWASP ASVS (niveau 2) pour le web en plus de MAS-L2.
- Dépôt privé : GitHub Pages exige un compte GitHub Pro / Team ; sinon dépôt
  public (le code serait public, les données restent dans chaque navigateur)
  ou autre hébergeur statique.
- Effacer les données du site = tout perdre : la sauvegarde chiffrée est le
  seul filet (bandeau sur l'accueil web).
- Suite : Argon2id dans un Web Worker pour ne plus figer l'écran ;
  tests d'intégration navigateur en CI (essais faits à la main : création du
  code, base chiffrée, verrou, hors ligne, sauvegarde, restauration).
