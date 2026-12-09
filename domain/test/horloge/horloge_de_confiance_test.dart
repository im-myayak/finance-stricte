import 'package:finance_domain/finance_domain.dart';
import 'package:test/test.dart';

final class _Systeme implements HeureSysteme {
  DateTime t = DateTime.utc(2026, 12, 9, 12);
  @override
  DateTime maintenant() => t;
}

final class _Reseau implements HeureReseau {
  DateTime? t;
  @override
  Future<DateTime?> heureReseau() async => t;
}

void main() {
  late _Systeme sys;
  late _Reseau reseau;
  late StockageSecuriseEnMemoire stockage;
  late HorlogeDeConfiance h;

  setUp(() {
    sys = _Systeme();
    reseau = _Reseau();
    stockage = StockageSecuriseEnMemoire();
    h = HorlogeDeConfiance(
      systeme: sys,
      reseau: reseau,
      stockage: stockage,
      ecartTolere: const Duration(minutes: 5),
      toleranceRecul: const Duration(seconds: 2),
    );
  });

  group('HorlogeDeConfiance.maintenant', () {
    test(
      "rend l'heure système en UTC et mémorise la plus grande vue",
      () async {
        expect(await h.maintenant(), DateTime.utc(2026, 12, 9, 12));
        expect(stockage.valeurs[HorlogeDeConfiance.cleMaxVue], isNotNull);
      },
    );

    test(
      "refuse un recul de l'heure du téléphone (contournement du quota)",
      () async {
        await h.maintenant();
        sys.t = DateTime.utc(2026, 9, 1);
        await expectLater(h.maintenant(), throwsA(isA<HorlogeReculee>()));
        expect(const HorlogeReculee().toString(), contains('reculée'));
      },
    );

    test(
      'le recul est détecté même après redémarrage (stockage sécurisé)',
      () async {
        await h.maintenant();
        final h2 = HorlogeDeConfiance(
          systeme: sys..t = DateTime.utc(2026, 12, 1),
          reseau: reseau,
          stockage: stockage,
          ecartTolere: const Duration(minutes: 5),
          toleranceRecul: Duration.zero,
        );
        await expectLater(h2.maintenant(), throwsA(isA<HorlogeReculee>()));
      },
    );

    test('petit recul toléré (resynchronisation) : temps monotone', () async {
      await h.maintenant();
      sys.t = sys.t.subtract(const Duration(seconds: 1));
      expect(await h.maintenant(), DateTime.utc(2026, 12, 9, 12));
    });

    test("convertit une heure locale en UTC", () async {
      sys.t = DateTime.utc(2026, 12, 10).toLocal();
      expect((await h.maintenant()).isUtc, isTrue);
    });
  });

  group('HorlogeDeConfiance.fiabilite (Q19)', () {
    test(
      'hors-ligne : limite acceptée, opérations sensibles autorisées',
      () async {
        final f = await h.fiabilite();
        expect(f, FiabiliteHorloge.horsLigne);
        expect(f.autoriseOperationSensible, isTrue);
      },
    );

    test('heure réseau concordante', () async {
      reseau.t = sys.t.add(const Duration(minutes: 4));
      expect(await h.fiabilite(), FiabiliteHorloge.verifieeReseau);
    });

    test(
      'date avancée détectée quand le réseau est là : R3/R4 bloqués',
      () async {
        reseau.t = sys.t.subtract(const Duration(days: 90));
        final f = await h.fiabilite();
        expect(f, FiabiliteHorloge.ecartSuspect);
        expect(f.autoriseOperationSensible, isFalse);
      },
    );
  });

  group('instantMinimal (attentes d’accès)', () {
    test('rend l’heure courante quand elle avance', () async {
      expect(await h.instantMinimal(), sys.t.toUtc());
    });

    test('heure reculée : rend la plus grande date vue, sans lever', () async {
      final avant = await h.maintenant();
      sys.t = sys.t.subtract(const Duration(days: 2));
      expect(await h.instantMinimal(), avant);
    });
  });
}
