import 'package:finance_domain/finance_domain.dart';
import 'package:test/test.dart';

void main() {
  RaisonPinRefuse? raison(String pin) {
    try {
      validerNouveauPin(pin);
      return null;
    } on PinRefuse catch (e) {
      return e.raison;
    }
  }

  test('US-01 : exactement 6 chiffres', () {
    for (final p in ['', '12345', '1234567', '12a456', ' 12345', '１２３４５６']) {
      expect(raison(p), RaisonPinRefuse.format, reason: p);
    }
  });

  test('motifs répétés refusés', () {
    for (final p in ['000000', '111111', '121212', '123123', '909090']) {
      expect(raison(p), RaisonPinRefuse.motifRepete, reason: p);
    }
  });

  test('suites refusées', () {
    for (final p in ['123456', '654321', '012345', '987654', '345678']) {
      expect(raison(p), RaisonPinRefuse.suite, reason: p);
    }
  });

  test('codes ordinaires acceptés', () {
    for (final p in ['482913', '102938', '112233', '135790']) {
      expect(raison(p), isNull, reason: p);
    }
  });

  test('libellés en français, sans révéler le code', () {
    expect(RaisonPinRefuse.format.libelle, contains('6 chiffres'));
    expect(
      const PinRefuse(RaisonPinRefuse.suite).toString(),
      'PinRefuse(suite)',
    );
  });
}
