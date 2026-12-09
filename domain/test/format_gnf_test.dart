import 'package:finance_domain/finance_domain.dart';
import 'package:test/test.dart';

/// Espace insécable utilisée comme séparateur (voir ADR 0004).
const s = ' ';

void main() {
  group('formaterGnf', () {
    test('exemple du cahier des charges : 5 000 000 GNF', () {
      expect(formaterGnf(const Gnf(5000000)), '5${s}000${s}000${s}GNF');
    });

    test(
      'après remplacement des espaces insécables, le texte est celui du CDC',
      () {
        expect(
          formaterGnf(const Gnf(5000000)).replaceAll(s, ' '),
          '5 000 000 GNF',
        );
        expect(
          formaterGnf(const Gnf(70000000)).replaceAll(s, ' '),
          '70 000 000 GNF',
        );
      },
    );

    test('petits montants, sans groupe', () {
      expect(formaterGnf(Gnf.zero), '0${s}GNF');
      expect(formaterGnf(const Gnf(7)), '7${s}GNF');
      expect(formaterGnf(const Gnf(999)), '999${s}GNF');
      expect(formaterGnf(const Gnf(1000)), '1${s}000${s}GNF');
    });

    test('jamais de décimales', () {
      expect(formaterGnf(const Gnf(1234567)), isNot(contains(',')));
      expect(formaterGnf(const Gnf(1234567)), isNot(contains('.')));
    });

    test('négatif avec le signe moins typographique', () {
      expect(formaterGnf(const Gnf(-1500)), '−1${s}500${s}GNF');
    });

    test('bornes int64', () {
      expect(
        formaterGnf(const Gnf(-0x8000000000000000)).replaceAll(s, ' '),
        '−9 223 372 036 854 775 808 GNF',
      );
      expect(
        formaterGnf(const Gnf(0x7FFFFFFFFFFFFFFF)).replaceAll(s, ' '),
        '9 223 372 036 854 775 807 GNF',
      );
    });

    test('sans unité', () {
      expect(
        formaterGnf(const Gnf(5000000), avecUnite: false),
        '5${s}000${s}000',
      );
    });
  });

  group('analyserMontantGnf', () {
    test('accepte chiffres, espaces ordinaires, insécables et fines', () {
      expect(analyserMontantGnf('5000000'), const Gnf(5000000));
      expect(analyserMontantGnf('5 000 000'), const Gnf(5000000));
      expect(analyserMontantGnf('5${s}000 000'), const Gnf(5000000));
      expect(analyserMontantGnf('  1 500 GNF '), const Gnf(1500));
      expect(analyserMontantGnf('1500 gnf'), const Gnf(1500));
    });

    test('relit ce que formaterGnf produit', () {
      for (final v in [0, 7, 1000, 5000000, -1500, 0x7FFFFFFFFFFFFFFF]) {
        expect(analyserMontantGnf(formaterGnf(Gnf(v))), Gnf(v));
      }
    });

    test('accepte le signe moins ASCII et typographique', () {
      expect(analyserMontantGnf('-1 500'), const Gnf(-1500));
      expect(analyserMontantGnf('−1 500'), const Gnf(-1500));
    });

    test('refuse décimales, lettres, vide et dépassement', () {
      for (final t in [
        '',
        '   ',
        'GNF',
        '1,5',
        '1.5',
        '1 500,00',
        'abc',
        '12a',
        '--5',
        '+5',
        '9223372036854775808',
        '- 5',
      ]) {
        expect(analyserMontantGnf(t), isNull, reason: 'entrée « $t »');
      }
    });
  });
}
