import 'package:finance_domain/finance_domain.dart';
import 'package:test/test.dart';

// RFC 6238, annexe B : secret ASCII "12345678901234567890", SHA-1. Les
// vecteurs à 8 chiffres sont tronqués aux 6 derniers (même calcul modulo 10⁶).
final _secret = '12345678901234567890'.codeUnits;
String _hex(List<int> o) =>
    o.map((x) => x.toRadixString(16).padLeft(2, '0')).join();

void main() {
  test('vecteurs RFC 6238 (SHA-1)', () {
    const vecteurs = {
      59: '287082',
      1111111109: '081804',
      1111111111: '050471',
      1234567890: '005924',
      2000000000: '279037',
    };
    vecteurs.forEach((t, code) {
      expect(VerificateurTotp.code(_secret, t ~/ 30), code, reason: 'T=$t');
    });
  });

  group('VerificateurTotp', () {
    late StockageSecuriseEnMemoire s;
    late VerificateurTotp v;
    final instant = DateTime.fromMillisecondsSinceEpoch(
      1111111111000,
      isUtc: true,
    );

    setUp(() {
      s = StockageSecuriseEnMemoire();
      s.valeurs[VerificateurTotp.cleSecret('mama')] = _hex(_secret);
      v = VerificateurTotp(s);
    });

    test('code juste → pas de temps', () async {
      expect(await v.verifier('mama', '050471', instant), 1111111111 ~/ 30);
    });

    test('fenêtre d’un pas de part et d’autre', () async {
      final pas = VerificateurTotp.pasA(instant);
      final avant = VerificateurTotp.code(_secret, pas - 1);
      final apres = VerificateurTotp.code(_secret, pas + 1);
      final loin = VerificateurTotp.code(_secret, pas + 2);
      expect(await v.verifier('mama', avant, instant), pas - 1);
      expect(await v.verifier('mama', apres, instant), pas + 1);
      expect(await v.verifier('mama', loin, instant), isNull);
    });

    test('code faux, mal formé, contact sans secret', () async {
      expect(await v.verifier('mama', '000000', instant), isNull);
      expect(await v.verifier('mama', '12345', instant), isNull);
      expect(await v.verifier('mama', 'abcdef', instant), isNull);
      expect(await v.verifier('inconnu', '050471', instant), isNull);
      s.valeurs[VerificateurTotp.cleSecret('x')] = 'abc';
      expect(await v.verifier('x', '050471', instant), isNull);
    });
  });
}
