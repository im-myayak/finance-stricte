'use strict';
// Service worker de Finance stricte (ADR 0012) : l'app fonctionne hors
// ligne. Les ressources de la version (ressources.json) sont mises en cache
// à l'installation, sauf les moteurs graphiques (canvaskit/, ~29 Mo pour
// toutes les variantes) : seule la variante que le navigateur charge
// vraiment est gardée, à la volée ou sur demande de la page ; la nouvelle version ne prend la main qu'une fois tous les
// onglets fermés (pas de mélange de deux versions dans une page ouverte).
//
// __VERSION__ est remplacé à la construction (tool/construire_web.sh) par
// l'empreinte de ressources.json : chaque déploiement change ce fichier,
// donc le navigateur installe la nouvelle version.
const VERSION = '__VERSION__';
const CACHE = 'finance-stricte-' + VERSION;

self.addEventListener('install', (event) => {
  event.waitUntil((async () => {
    const reponse = await fetch('ressources.json', { cache: 'no-store' });
    if (!reponse.ok) throw new Error('ressources.json');
    const fichiers = await reponse.json();
    const cache = await caches.open(CACHE);
    await cache.addAll(fichiers.map((f) => new Request(f, { cache: 'reload' })));
  })());
});

self.addEventListener('activate', (event) => {
  event.waitUntil((async () => {
    for (const nom of await caches.keys()) {
      if (nom.startsWith('finance-stricte-') && nom !== CACHE) {
        await caches.delete(nom);
      }
    }
    await self.clients.claim();
  })());
});

self.addEventListener('fetch', (event) => {
  const requete = event.request;
  const url = new URL(requete.url);
  // Autre origine, écriture, ou contrôle de l'heure réseau (cache:
  // no-store, HEAD) : directement au réseau.
  if (url.origin !== self.location.origin) return;
  if (requete.method !== 'GET' || requete.cache === 'no-store') return;
  event.respondWith((async () => {
    const cache = await caches.open(CACHE);
    if (requete.mode === 'navigate') {
      return (await cache.match('index.html')) ?? fetch(requete);
    }
    const trouvee = await cache.match(requete, { ignoreSearch: true });
    if (trouvee) return trouvee;
    const reponse = await fetch(requete);
    if (reponse.ok && reponse.type === 'basic') {
      await cache.put(requete, reponse.clone());
    }
    return reponse;
  })());
});

// Au premier chargement, la page n'est pas encore servie par ce worker : elle
// lui envoie la liste des fichiers déjà chargés (même origine) à garder.
self.addEventListener('message', (event) => {
  const urls = event.data && event.data.type === 'garder' ? event.data.urls : null;
  if (!Array.isArray(urls)) return;
  event.waitUntil((async () => {
    const cache = await caches.open(CACHE);
    for (const u of urls) {
      const url = new URL(u, self.location.href);
      if (url.origin !== self.location.origin) continue;
      if (!url.pathname.startsWith(new URL('./', self.location.href).pathname)) continue;
      if (await cache.match(url.href, { ignoreSearch: true })) continue;
      try {
        await cache.add(new Request(url.href, { cache: 'force-cache' }));
      } catch (e) {
        // Hors ligne : réessayé au prochain lancement.
      }
    }
  })());
});
