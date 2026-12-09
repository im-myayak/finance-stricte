import 'package:finance_domain/finance_domain.dart';
import 'package:test/test.dart';

import 'banc.dart';

void main() {
  late Banc b;
  setUp(() async {
    b = await Banc.creer();
    await b.installer();
    await b.salaire(5000000); // disponible 2 000 000
  });

  group('R2 — budget bloquant', () {
    test('dépense sous le plafond acceptée', () async {
      final e = (await b.ok(b.depense(300000))).single;
      expect(e.donnees['depassement'], isFalse);
      expect(b.disponible, const Gnf(1700000));
      expect(
        b.etat.depenseCategorie('alim', b.etat.periodeOuverte!),
        const Gnf(300000),
      );
      expect(b.solde('banque'), const Gnf(4700000));
    });

    test('dépassement du plafond refusé sans déblocage', () async {
      await b.ok(b.depense(900000));
      final r = await b.bloque(b.depense(200000, id: 'd2'));
      final besoin = r.besoins.single as DepassementPlafond;
      expect(besoin.categorie, 'alim');
      expect(besoin.plafond, const Gnf(1000000));
      expect(besoin.totalApres, const Gnf(1100000));
      expect(r.urgencePossible, isTrue);
      expect(
        b.etat.depenseCategorie('alim', b.etat.periodeOuverte!),
        const Gnf(900000),
      );
    });

    test('dépassement accepté par urgence (≤ 25 %), marqué et tracé', () async {
      await b.ok(b.depense(900000));
      final entrees = await b.ok(
        b.depense(200000, id: 'd2'),
        d: const DeblocageUrgence(motif: 'médicaments'),
      );
      expect(entrees.map((e) => e.type), [Ev.deblocageAccorde, Ev.depense]);
      expect(entrees[0].donnees['voie'], 'urgence');
      expect(entrees[0].donnees['motif'], 'médicaments');
      expect(entrees[1].donnees['depassement'], isTrue);
      expect(b.etat.trimestresUrgence, {'2026-T4'});
      await b.verifierRejeu();
    });

    test('au-delà de 25 % : l’urgence ne suffit pas (Q10)', () async {
      final r = await b.bloque(b.depense(1300000));
      expect(r.urgencePossible, isFalse);
      await b.refus(
        b.depense(1300000),
        CodeRefus.urgenceInsuffisante,
        d: const DeblocageUrgence(motif: 'x'),
      );
      expect(b.etat.trimestresUrgence, isEmpty);
    });

    test('exactement plafond + 25 % : urgence possible', () async {
      final r = await b.bloque(b.depense(1250000));
      expect(r.urgencePossible, isTrue);
    });

    test('le disponible ne devient jamais négatif sans déblocage', () async {
      await b.ok(const ModifierPlafond('alim', Gnf(5000000)));
      b.allerAu(Jour(2026, 12, 26));
      await b.salaire(4000000, id: 's2'); // 1 000 000 disponible
      final r = await b.bloque(b.depense(1500000));
      expect(
        (r.besoins.single as DisponibleInsuffisant).manque,
        const Gnf(500000),
      );
      expect(r.urgencePossible, isFalse);
    });

    test('Q18 : solde négatif interdit en espèces, non déblocable', () async {
      await b.refus(
        b.depense(100001, compte: 'cash'),
        CodeRefus.soldeInsuffisant,
      );
      await b.refus(
        b.depense(100001, compte: 'cash'),
        CodeRefus.soldeInsuffisant,
        d: const DeblocageUrgence(motif: 'x'),
      );
      await b.ok(b.depense(100000, compte: 'cash'));
      expect(b.solde('cash'), Gnf.zero);
    });

    test('Q18 : découvert bancaire autorisé et signalé', () async {
      await b.ok(
        Transferer(
          id: 't',
          source: 'banque',
          destination: 'om',
          montant: const Gnf(4900000),
          jour: b.aujourdhui,
        ),
      );
      await b.ok(b.depense(300000));
      expect(b.solde('banque'), const Gnf(-200000));
      expect(b.etat.comptes['banque']!.enDecouvert, isTrue);
    });

    test('contrôles de saisie', () async {
      await b.refus(b.depense(0), CodeRefus.montantInvalide);
      await b.refus(
        b.depense(10, categorie: null),
        CodeRefus.categorieObligatoire,
      );
      await b.refus(b.depense(10, categorie: 'x'), CodeRefus.categorieInconnue);
      await b.refus(b.depense(10, compte: 'x'), CodeRefus.compteInconnu);
      await b.refus(
        b.depense(10, jour: b.aujourdhui.ajouterJours(1)),
        CodeRefus.dateFuture,
      );
      await b.ok(const ArchiverCategorie('transport'));
      await b.refus(
        b.depense(10, categorie: 'transport'),
        CodeRefus.categorieArchivee,
      );
      await b.ok(const ArchiverCompte('om'));
      await b.refus(b.depense(10, compte: 'om'), CodeRefus.compteArchive);
    });
  });

  group('R2 — Q5 période de paie et dépenses antidatées', () {
    test('une dépense antidatée compte dans la période de sa date', () async {
      await b.ok(b.depense(100000, jour: Jour(2026, 11, 26)));
      expect(
        b.etat.depenseCategorie('alim', b.etat.periodeOuverte!),
        const Gnf(100000),
      );
    });

    test('une date dans une période clôturée est refusée', () async {
      b.allerAu(Jour(2026, 12, 26));
      await b.refus(
        b.depense(10, jour: Jour(2026, 12, 24)),
        CodeRefus.periodeCloturee,
      );
    });

    test('nouvelle période : compteurs de catégorie remis à zéro', () async {
      await b.ok(b.depense(900000));
      b.allerAu(Jour(2026, 12, 25));
      await b.salaire(5000000, id: 's2');
      await b.ok(b.depense(900000, id: 'd2'));
      expect(
        b.etat.depenseCategorie('alim', b.etat.periodeOuverte!),
        const Gnf(900000),
      );
    });
  });

  group('R2 — Q6 modification des plafonds', () {
    test('baisse libre et immédiate', () async {
      await b.ok(const ModifierPlafond('alim', Gnf(200000)));
      final r = await b.bloque(b.depense(300000));
      expect(
        (r.besoins.single as DepassementPlafond).plafond,
        const Gnf(200000),
      );
    });

    test('hausse effective à la période suivante seulement', () async {
      await b.ok(const ModifierPlafond('alim', Gnf(1500000)));
      await b.bloque(b.depense(1200000));
      b.allerAu(Jour(2026, 12, 25));
      await b.salaire(5000000, id: 's2');
      await b.ok(b.depense(1200000));
    });

    test('hausse immédiate : passe par R4 (urgence ≤ +25 %)', () async {
      final r = await b.bloque(
        const ModifierPlafond('alim', Gnf(1250000), immediat: true),
      );
      expect(r.besoins.single, isA<HaussePlafondImmediate>());
      expect(r.urgencePossible, isTrue);
      await b.ok(
        const ModifierPlafond('alim', Gnf(1250000), immediat: true),
        d: const DeblocageUrgence(motif: 'fête'),
      );
      await b.ok(b.depense(1200000));
      final r2 = await b.bloque(
        const ModifierPlafond('transport', Gnf(600000), immediat: true),
      );
      expect(r2.urgencePossible, isFalse);
    });

    test('une baisse annule une hausse différée', () async {
      await b.ok(const ModifierPlafond('alim', Gnf(3000000)));
      await b.ok(const ModifierPlafond('alim', Gnf(800000)));
      b.allerAu(Jour(2026, 12, 25));
      expect(
        b.etat.categories['alim']!.plafondPour(
          PeriodeDePaie.contenant(b.aujourdhui, 25),
        ),
        const Gnf(800000),
      );
    });

    test('plafond négatif ou catégorie inconnue refusés', () async {
      await b.refus(
        const ModifierPlafond('alim', Gnf(-1)),
        CodeRefus.montantInvalide,
      );
      await b.refus(
        const ModifierPlafond('x', Gnf(1)),
        CodeRefus.categorieInconnue,
      );
    });
  });

  group('Transferts (Q15)', () {
    Transferer t({int montant = 1000000, int frais = 0, String id = 't'}) =>
        Transferer(
          id: id,
          source: 'banque',
          destination: 'om',
          montant: Gnf(montant),
          jour: b.aujourdhui,
          frais: Gnf(frais),
        );

    test('hors budget ; frais en catégorie Frais, plafonnée', () async {
      await b.ok(t(frais: 10000));
      expect(b.solde('banque'), const Gnf(3990000));
      expect(b.solde('om'), const Gnf(1000000));
      expect(b.disponible, const Gnf(1990000));
      expect(
        b.etat.depenseCategorie('frais', b.etat.periodeOuverte!),
        const Gnf(10000),
      );
      final r = await b.bloque(t(frais: 45000, id: 't2'));
      expect(r.besoins.single, isA<DepassementPlafond>());
      await b.verifierRejeu();
    });

    test('Q18 sur le compte source, frais compris', () async {
      await b.ok(t(montant: 1000000));
      await b.refus(
        Transferer(
          id: 't2',
          source: 'om',
          destination: 'cash',
          montant: const Gnf(1000000),
          jour: b.aujourdhui,
          frais: const Gnf(1),
        ),
        CodeRefus.soldeInsuffisant,
      );
    });

    test('contrôles', () async {
      await b.refus(t(montant: 0), CodeRefus.montantInvalide);
      await b.refus(t(frais: -1), CodeRefus.montantInvalide);
      await b.refus(
        Transferer(
          id: 't',
          source: 'om',
          destination: 'om',
          montant: const Gnf(1),
          jour: b.aujourdhui,
        ),
        CodeRefus.memeCompte,
      );
      await b.ok(const ArchiverCategorie('frais'));
      await b.refus(t(frais: 1), CodeRefus.categorieFraisAbsente);
    });
  });
}
