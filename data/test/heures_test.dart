import 'dart:io';

import 'package:finance_data/finance_data.dart';
import 'package:test/test.dart';

void main() {
  test('heure système en UTC', () {
    final t = const HeureSystemeLocale().maintenant();
    expect(t.isUtc, isTrue);
    expect(DateTime.now().toUtc().difference(t).inSeconds.abs(), lessThan(5));
  });

  test('sources par défaut : HTTPS uniquement', () {
    expect(HeureReseauHttps.sourcesParDefaut.map((u) => u.scheme).toSet(), {
      'https',
    });
  });

  group('heure réseau', () {
    late HttpServer serveur;
    final date = DateTime.utc(2026, 12, 9, 10, 30, 15);
    var requetes = <HttpRequest>[];

    setUp(() async {
      requetes = [];
      serveur = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      serveur.listen((r) {
        requetes.add(r);
        r.response.headers.date = date;
        r.response.close();
      });
    });
    tearDown(() => serveur.close(force: true));

    Uri local() => Uri.http('127.0.0.1:${serveur.port}', '/');

    test('lit l’en-tête Date, sans rien envoyer de l’utilisateur', () async {
      final h = HeureReseauHttps(sources: [local()]);
      expect(await h.heureReseau(), date);
      final r = requetes.single;
      expect(r.method, 'HEAD');
      expect(r.uri.query, isEmpty);
      expect(r.headers.value(HttpHeaders.cookieHeader), isNull);
      expect(r.headers.value(HttpHeaders.userAgentHeader), 'finance-stricte');
    });

    test('source injoignable : passe à la suivante', () async {
      final h = HeureReseauHttps(
        sources: [Uri.http('127.0.0.1:1', '/'), local()],
        delai: const Duration(seconds: 2),
      );
      expect(await h.heureReseau(), date);
    });

    test('hors-ligne : null (Q19)', () async {
      final h = HeureReseauHttps(
        sources: [Uri.http('127.0.0.1:1', '/')],
        delai: const Duration(seconds: 2),
      );
      expect(await h.heureReseau(), isNull);
    });
  });

  group('date HTTP (web, sans dart:io)', () {
    test('IMF-fixdate', () {
      expect(
        lireDateHttp('Sun, 06 Nov 1994 08:49:37 GMT'),
        DateTime.utc(1994, 11, 6, 8, 49, 37),
      );
      expect(
        lireDateHttp(HttpDate.format(DateTime.utc(2026, 12, 9, 10, 30, 15))),
        DateTime.utc(2026, 12, 9, 10, 30, 15),
      );
    });

    test('format inconnu ou mois faux : null', () {
      expect(lireDateHttp('Sunday, 06-Nov-94 08:49:37 GMT'), isNull);
      expect(lireDateHttp('Sun, 06 Xyz 1994 08:49:37 GMT'), isNull);
      expect(lireDateHttp(''), isNull);
    });
  });
}
