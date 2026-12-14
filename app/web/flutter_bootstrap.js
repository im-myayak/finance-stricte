{{flutter_js}}
{{flutter_build_config}}

// Finance stricte (ADR 0012) : WebAssembly seulement. Les montants sont des
// entiers 64 bits (GNF) ; la version JavaScript ne sait représenter
// exactement que 53 bits. Pas de repli : on refuse plutôt que d'arrondir.
(function () {
  const wasm = _flutter.buildConfig.builds.filter(
    (b) => b.compileTarget === 'dart2wasm',
  );
  if (!_flutter.supportsDart2Wasm || wasm.length === 0) {
    document.getElementById('non-supporte').hidden = false;
    document.getElementById('chargement').hidden = true;
    return;
  }
  _flutter.buildConfig.builds = wasm;
  _flutter.loader.load({
    onEntrypointLoaded: async (moteur) => {
      const app = await moteur.initializeEngine();
      document.getElementById('chargement').remove();
      await app.runApp();
    },
  });
})();

if ('serviceWorker' in navigator) {
  // Demande au worker de garder les fichiers déjà chargés par la page (dont
  // la variante du moteur graphique), pour le fonctionnement hors ligne.
  const garder = async () => {
    const pret = await navigator.serviceWorker.ready;
    const urls = performance.getEntriesByType('resource')
      .map((e) => e.name)
      .filter((u) => u.startsWith(location.origin));
    (pret.active || navigator.serviceWorker.controller)?.postMessage({ type: 'garder', urls });
  };
  window.addEventListener('load', () => {
    navigator.serviceWorker.register('sw.js', { scope: './' })
      .then(() => setTimeout(garder, 5000))
      .catch(() => {});
  });
}
