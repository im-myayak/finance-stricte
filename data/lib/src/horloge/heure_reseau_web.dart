import 'dart:js_interop';

import 'package:finance_domain/finance_domain.dart';
import 'package:web/web.dart' as web;

import 'heures.dart';

/// Heure réseau sur le web (Q19, ADR 0012) : en-tête `Date` d'une requête
/// HEAD vers l'origine de l'app elle-même (GitHub Pages, HTTPS).
///
/// Une requête vers un autre site ne peut pas lire `Date` (en-tête hors de
/// la liste CORS). Même origine : aucun tiers ne voit les contrôles, et le
/// service worker est contourné (`cache: no-store`). Sans réseau : `null`.
final class HeureReseauMemeOrigine implements HeureReseau {
  HeureReseauMemeOrigine({
    this.chemin = 'version.json',
    this.delai = const Duration(seconds: 4),
  });

  final String chemin;
  final Duration delai;

  @override
  Future<DateTime?> heureReseau() async {
    try {
      final reponse = await web.window
          .fetch(
            chemin.toJS,
            web.RequestInit(
              method: 'HEAD',
              cache: 'no-store',
              credentials: 'omit',
              redirect: 'error',
            ),
          )
          .toDart
          .timeout(delai);
      final date = reponse.headers.get('date');
      if (!reponse.ok || date == null) return null;
      return lireDateHttp(date);
    } on Object {
      return null;
    }
  }
}
