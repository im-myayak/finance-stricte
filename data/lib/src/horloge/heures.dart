import 'dart:async';
import 'dart:io';

import 'package:finance_domain/finance_domain.dart';

/// Heure du système (modifiable par l'utilisateur).
final class HeureSystemeLocale implements HeureSysteme {
  const HeureSystemeLocale();

  @override
  DateTime maintenant() => DateTime.now().toUtc();
}

/// Heure réseau (Q19, ADR 0011) : en-tête `Date` d'une réponse HTTPS.
///
/// TLS authentifie le serveur, contrairement à NTP en clair qu'un réseau
/// hostile peut falsifier. Précision à la seconde, suffisante face à une
/// tolérance de 10 min. Aucune donnée de l'utilisateur n'est envoyée
/// (requête HEAD sans cookie ni paramètre). Sans réseau : `null`.
final class HeureReseauHttps implements HeureReseau {
  HeureReseauHttps({
    List<Uri>? sources,
    this.delai = const Duration(seconds: 4),
    HttpClient Function()? client,
  }) : sources = sources ?? sourcesParDefaut,
       _client = client ?? HttpClient.new;

  static final List<Uri> sourcesParDefaut = [
    Uri.https('www.cloudflare.com', '/'),
    Uri.https('www.google.com', '/'),
  ];

  final List<Uri> sources;
  final Duration delai;
  final HttpClient Function() _client;

  @override
  Future<DateTime?> heureReseau() async {
    final client = _client()
      ..connectionTimeout = delai
      ..userAgent = 'finance-stricte';
    try {
      for (final uri in sources) {
        try {
          final requete = await client.headUrl(uri).timeout(delai);
          requete.followRedirects = false;
          final reponse = await requete.close().timeout(delai);
          await reponse.drain<void>();
          final date = reponse.headers.value(HttpHeaders.dateHeader);
          if (date != null) return HttpDate.parse(date).toUtc();
        } on Exception {
          // Source suivante.
        }
      }
      return null;
    } finally {
      client.close(force: true);
    }
  }
}
