import 'package:finance_domain/finance_domain.dart';
import 'package:test/test.dart';

const _maxInt64 = 0x7FFFFFFFFFFFFFFF;
const _minInt64 = -0x8000000000000000;

void main() {
  group('Gnf : construction et égalité', () {
    test('zéro vaut 0', () {
      expect(Gnf.zero.valeur, 0);
      expect(Gnf.zero.estNul, isTrue);
    });

    test('deux montants de même valeur sont égaux et ont le même hash', () {
      expect(const Gnf(5000000), const Gnf(5000000));
      expect(const Gnf(5000000).hashCode, const Gnf(5000000).hashCode);
      expect(const Gnf(1), isNot(const Gnf(2)));
    });

    test('signe', () {
      expect(const Gnf(1).estPositif, isTrue);
      expect(const Gnf(-1).estNegatif, isTrue);
      expect(Gnf.zero.estPositif, isFalse);
      expect(Gnf.zero.estNegatif, isFalse);
    });
  });

  group('Gnf : arithmétique', () {
    test('addition et soustraction', () {
      expect(const Gnf(5000000) + const Gnf(1000000), const Gnf(6000000));
      expect(const Gnf(5000000) - const Gnf(500000), const Gnf(4500000));
      expect(-const Gnf(300), const Gnf(-300));
    });

    test('multiplication par un entier', () {
      expect(const Gnf(1000000).fois(70), const Gnf(70000000));
      expect(const Gnf(-3).fois(4), const Gnf(-12));
    });

    test(
      'le dépassement de capacité int64 lève une erreur au lieu de boucler',
      () {
        expect(
          () => const Gnf(_maxInt64) + const Gnf(1),
          throwsA(isA<DepassementCapaciteGnf>()),
        );
        expect(
          () => const Gnf(_minInt64) - const Gnf(1),
          throwsA(isA<DepassementCapaciteGnf>()),
        );
        expect(
          () => -const Gnf(_minInt64),
          throwsA(isA<DepassementCapaciteGnf>()),
        );
        expect(
          () => const Gnf(_maxInt64).fois(2),
          throwsA(isA<DepassementCapaciteGnf>()),
        );
        expect(
          () => const Gnf(_minInt64).fois(-1),
          throwsA(isA<DepassementCapaciteGnf>()),
        );
      },
    );

    test('les bornes elles-mêmes restent valides', () {
      expect((const Gnf(_maxInt64 - 1) + const Gnf(1)).valeur, _maxInt64);
      expect((const Gnf(_minInt64 + 1) - const Gnf(1)).valeur, _minInt64);
      expect(const Gnf(_maxInt64).fois(1).valeur, _maxInt64);
      expect(const Gnf(5).fois(0), Gnf.zero);
    });

    test('le message de dépassement ne contient aucun montant', () {
      try {
        const Gnf(_maxInt64) + const Gnf(123456);
        fail('doit lever');
      } on DepassementCapaciteGnf catch (e) {
        expect(e.toString(), isNot(contains('123456')));
        expect(e.toString(), isNot(contains('$_maxInt64')));
      }
    });
  });

  group('Gnf : pourcentage avec arrondi explicite', () {
    test('exact', () {
      expect(
        const Gnf(5000000).pourcentage(20, arrondi: Arrondi.versLeBas),
        const Gnf(1000000),
      );
    });

    test('arrondi vers le haut et vers le bas', () {
      // 20 % de 1 001 = 200,2
      expect(
        const Gnf(1001).pourcentage(20, arrondi: Arrondi.versLeHaut),
        const Gnf(201),
      );
      expect(
        const Gnf(1001).pourcentage(20, arrondi: Arrondi.versLeBas),
        const Gnf(200),
      );
    });

    test(
      'montants négatifs : vers le bas = plancher, vers le haut = plafond',
      () {
        // 20 % de -1 001 = -200,2
        expect(
          const Gnf(-1001).pourcentage(20, arrondi: Arrondi.versLeBas),
          const Gnf(-201),
        );
        expect(
          const Gnf(-1001).pourcentage(20, arrondi: Arrondi.versLeHaut),
          const Gnf(-200),
        );
      },
    );

    test('pas de dépassement intermédiaire sur les grands montants', () {
      expect(
        const Gnf(_maxInt64).pourcentage(50, arrondi: Arrondi.versLeBas),
        const Gnf(_maxInt64 ~/ 2),
      );
    });

    test('0 % et 100 %', () {
      expect(
        const Gnf(777).pourcentage(0, arrondi: Arrondi.versLeHaut),
        Gnf.zero,
      );
      expect(
        const Gnf(777).pourcentage(100, arrondi: Arrondi.versLeHaut),
        const Gnf(777),
      );
    });

    test('un pourcentage négatif ou supérieur à 100 est refusé', () {
      expect(
        () => const Gnf(1).pourcentage(-1, arrondi: Arrondi.versLeBas),
        throwsArgumentError,
      );
      expect(
        () => const Gnf(1).pourcentage(101, arrondi: Arrondi.versLeBas),
        throwsArgumentError,
      );
    });
  });

  group('Gnf : comparaison', () {
    test('opérateurs', () {
      expect(const Gnf(1) < const Gnf(2), isTrue);
      expect(const Gnf(2) > const Gnf(1), isTrue);
      expect(const Gnf(2) <= const Gnf(2), isTrue);
      expect(const Gnf(2) >= const Gnf(3), isFalse);
      expect(const Gnf(3).compareTo(const Gnf(3)), 0);
    });

    test('tri', () {
      final l = [const Gnf(3), const Gnf(-1), const Gnf(2)]..sort();
      expect(l, [const Gnf(-1), const Gnf(2), const Gnf(3)]);
    });

    test('min et max', () {
      expect(Gnf.min(const Gnf(3), const Gnf(-1)), const Gnf(-1));
      expect(Gnf.max(const Gnf(3), const Gnf(-1)), const Gnf(3));
    });
  });

  group('Gnf : toString', () {
    test('ne révèle pas le montant (évite les fuites dans les journaux)', () {
      expect(const Gnf(5000000).toString(), isNot(contains('5000000')));
      expect(const Gnf(5000000).toString(), isNot(contains('5 000 000')));
    });
  });
}
