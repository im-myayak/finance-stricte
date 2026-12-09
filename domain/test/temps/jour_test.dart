import 'package:finance_domain/finance_domain.dart';
import 'package:test/test.dart';

void main() {
  group('Jour', () {
    test('construction, ISO, comparaison', () {
      final j = Jour(2026, 2, 28);
      expect(j.iso, '2026-02-28');
      expect(j.toString(), '2026-02-28');
      expect(Jour.iso('2026-02-28'), j);
      expect(j.hashCode, Jour(2026, 2, 28).hashCode);
      expect(j.ajouterJours(1), Jour(2026, 3, 1));
      expect(j < Jour(2026, 3, 1), isTrue);
      expect(j <= j, isTrue);
      expect(j > Jour(2026, 1, 1), isTrue);
      expect(j >= j, isTrue);
      expect(
        Jour.depuisInstant(DateTime.utc(2026, 12, 9, 23, 59)),
        Jour(2026, 12, 9),
      );
    });

    test('dates invalides refusées', () {
      expect(() => Jour(2026, 2, 29), throwsArgumentError);
      expect(() => Jour.iso('2026-2-1'), throwsFormatException);
    });

    test('trimestre civil (quota d’urgence)', () {
      expect(Jour(2026, 1, 1).trimestre, '2026-T1');
      expect(Jour(2026, 3, 31).trimestre, '2026-T1');
      expect(Jour(2026, 4, 1).trimestre, '2026-T2');
      expect(Jour(2026, 12, 31).trimestre, '2026-T4');
    });

    test('borne ramène au dernier jour du mois', () {
      expect(Jour.borne(2026, 2, 31), Jour(2026, 2, 28));
      expect(Jour.borne(2028, 2, 30), Jour(2028, 2, 29));
      expect(Jour.borne(2026, 13, 5), Jour(2027, 1, 5));
      expect(Jour.borne(2026, 0, 31), Jour(2025, 12, 31));
    });
  });

  group('PeriodeDePaie (Q5)', () {
    test('du jour de paie inclus au suivant exclu', () {
      final p = PeriodeDePaie.contenant(Jour(2026, 12, 9), 25);
      expect(p.debut, Jour(2026, 11, 25));
      expect(p.fin, Jour(2026, 12, 25));
      expect(p.cle, '2026-11-25');
      expect(p.contient(Jour(2026, 11, 25)), isTrue);
      expect(p.contient(Jour(2026, 12, 25)), isFalse);
      expect(p.suivante.debut, Jour(2026, 12, 25));
      expect(p.toString(), contains('2026-11-25'));
      expect(p, PeriodeDePaie.contenant(Jour(2026, 11, 30), 25));
      expect(
        p.hashCode,
        PeriodeDePaie.contenant(Jour(2026, 11, 30), 25).hashCode,
      );
    });

    test('jour de paie 31 en février', () {
      final p = PeriodeDePaie.contenant(Jour(2027, 3, 1), 31);
      expect(p.debut, Jour(2027, 2, 28));
      expect(p.fin, Jour(2027, 3, 31));
      expect(
        PeriodeDePaie.contenant(Jour(2027, 2, 27), 31).debut,
        Jour(2027, 1, 31),
      );
    });

    test('changement d’année', () {
      final p = PeriodeDePaie.contenant(Jour(2027, 1, 3), 25);
      expect(p.debut, Jour(2026, 12, 25));
      expect(p.fin, Jour(2027, 1, 25));
    });

    test('jour de paie invalide', () {
      expect(
        () => PeriodeDePaie.contenant(Jour(2026, 1, 1), 0),
        throwsArgumentError,
      );
      expect(
        () => PeriodeDePaie.contenant(Jour(2026, 1, 1), 32),
        throwsArgumentError,
      );
    });
  });

  group('PeriodeDePaie.transition (changement du jour de paie)', () {
    test('finit au nouveau jour de paie', () {
      final p = PeriodeDePaie.transition(Jour(2026, 12, 25), 10);
      expect(p.debut, Jour(2026, 12, 25));
      expect(p.fin, Jour(2027, 1, 10));
      expect(p.suivante.debut, Jour(2027, 1, 10));
      expect(p.suivante.fin, Jour(2027, 2, 10));
    });

    test('jamais moins de 15 jours', () {
      final p = PeriodeDePaie.transition(Jour(2026, 12, 25), 26);
      expect(p.fin, Jour(2027, 1, 26));
      expect(
        PeriodeDePaie.transition(Jour(2026, 12, 25), 5).fin,
        Jour(2027, 2, 5),
      );
    });

    test('jour invalide', () {
      expect(
        () => PeriodeDePaie.transition(Jour(2026, 12, 25), 0),
        throwsArgumentError,
      );
    });
  });
}
