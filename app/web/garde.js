// GitHub Pages ne permet pas l'en-tête frame-ancestors : on refuse
// d'afficher l'app dans un cadre (détournement de clics, ADR 0012).
if (window.top !== window.self) {
  document.documentElement.textContent = '';
  window.top.location = window.self.location;
}
