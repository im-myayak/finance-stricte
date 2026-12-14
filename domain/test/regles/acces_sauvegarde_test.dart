import 'dart:typed_data';

import 'package:finance_domain/finance_domain.dart';
import 'package:test/test.dart';

import 'banc.dart';

void main() {
  late Banc b;
  setUp(() async {
    b = await Banc.creer();
    await b.installer();
  });

  Future<void> designerMama() async {
    b.enroler('mama');
    await b.ok(
      DesignerPersonneDeConfiance(
        id: 'mama',
        nom: 'Maman',
        code: b.code('mama'),
      ),
    );
    b.avancer(const Duration(minutes: 1));
  }

  group('Q16 : PIN oublié, code de la personne de confiance', () {
    test('sans personne de confiance : refusé', () async {
      await b.refus(
        const ReinitialiserPin('123456'),
        CodeRefus.aucunePersonneDeConfiance,
      );
    });

    test(
      'code valide : preuve inscrite au journal, pas mémorisé (Q17)',
      () async {
        await designerMama();
        final e = await b.ok(ReinitialiserPin(b.code('mama')));
        expect(e.single.type, Ev.pinReinitialise);
        expect(e.single.donnees['contact'], 'mama');
        final pas = e.single.donnees['pas']! as int;
        expect(b.stockage.valeurs[MoteurRegles.cleDernierPas('mama')], '$pas');
        expect(b.etat.derniersPas['mama'], pas);
      },
    );

    test('code faux ou déjà utilisé : refusé', () async {
      await designerMama();
      await b.refus(const ReinitialiserPin('000000'), CodeRefus.codeInvalide);
      final code = b.code('mama');
      await b.ok(ReinitialiserPin(code));
      await b.refus(ReinitialiserPin(code), CodeRefus.codeInvalide);
    });
  });

  group('Restauration (R5, Q17)', () {
    test('la restauration est tracée au journal', () async {
      final du = DateTime.utc(2026, 11, 1);
      final e = await b.ok(
        ConsignerRestauration(sauvegardeDu: du, derniereSequence: 12),
      );
      expect(e.single.type, Ev.sauvegardeRestauree);
      expect(e.single.donnees['derniere_sequence'], 12);
      expect(e.single.donnees['sauvegarde_du_us'], du.microsecondsSinceEpoch);
    });

    test('tracée même avant la configuration', () async {
      final vierge = await Banc.creer();
      await vierge.ok(
        ConsignerRestauration(sauvegardeDu: Banc.debut, derniereSequence: 0),
      );
      await vierge.refus(
        ConsignerRestauration(sauvegardeDu: Banc.debut, derniereSequence: -1),
        CodeRefus.operationInconnue,
      );
    });
  });

  group('Point de contrôle hors de la base (ADR 0007)', () {
    test('mémorisé après chaque inscription', () async {
      final pdc = PointDeControle.deserialiser(
        b.stockage.valeurs[MoteurRegles.clePointDeControle]!,
      )!;
      expect(pdc.sequence, b.journal.brut.length);
    });

    test(
      'dernières entrées supprimées : journal tronqué au démarrage',
      () async {
        b.journal.brut.removeLast();
        await expectLater(
          b.rouvrir(),
          throwsA(
            isA<JournalCorrompu>().having(
              (e) => e.rupture.cause,
              'cause',
              CauseRupture.tronque,
            ),
          ),
        );
      },
    );

    test('point de contrôle illisible : refus d’ouvrir', () async {
      b.stockage.valeurs[MoteurRegles.clePointDeControle] = 'n importe quoi';
      await expectLater(b.rouvrir(), throwsA(isA<JournalCorrompu>()));
    });

    test('point de contrôle forgé : refus d’ouvrir', () async {
      final pdc = PointDeControle.deserialiser(
        b.stockage.valeurs[MoteurRegles.clePointDeControle]!,
      )!;
      b.stockage.valeurs[MoteurRegles.clePointDeControle] = PointDeControle(
        pdc.sequence,
        pdc.mac,
        Uint8List(32),
      ).serialiser();
      await expectLater(
        b.rouvrir(),
        throwsA(
          isA<JournalCorrompu>().having(
            (e) => e.rupture.cause,
            'cause',
            CauseRupture.pointDeControleInvalide,
          ),
        ),
      );
    });
  });
}
