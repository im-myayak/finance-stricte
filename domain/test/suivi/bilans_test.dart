import 'package:finance_domain/finance_domain.dart';
import 'package:test/test.dart';

import '../regles/banc.dart';

/// US-09 : voir mon bilan du mois (période de paie, Q5). Revenus, dépenses
/// par catégorie, épargne, dépassements ; séries sur 12 périodes.
void main() {
  late Banc b;
  setUp(() async {
    b = await Banc.creer();
    await b.installer();
  });

  Future<Bilans> bilans() async =>
      Bilans.calculer(await b.moteur.journal().toList());

  test('une période par période de paie, même sans opération', () async {
    final r = await bilans();
    expect(r.periodes.single.debut, Jour(2026, 11, 25));
    expect(r.periodes.single.fin, isNull);
    expect(r.periodes.single.revenus, Gnf.zero);
  });

  test('revenus, dépenses par catégorie, épargne R1', () async {
    await b.salaire(5000000); // engagements 2 M, coffre 1 M, dispo 2 M
    await b.ok(b.depense(300000, id: 'd1'));
    await b.ok(b.depense(100000, id: 'd2', categorie: 'transport'));
    await b.ok(b.depense(50000, id: 'd3'));
    final p = (await bilans()).periodes.single;
    expect(p.revenus, const Gnf(5000000));
    expect(p.depensesParCategorie, {
      'alim': const Gnf(350000),
      'transport': const Gnf(100000),
    });
    expect(p.depensesCourantes, const Gnf(450000));
    expect(p.epargne, const Gnf(1000000));
    expect(p.totalDepenses, const Gnf(450000));
  });

  test('frais Mobile Money et frais de transfert : catégorie Frais', () async {
    await b.salaire(5000000);
    await b.ok(
      SaisirDepense(
        id: 'm1',
        compte: 'banque',
        montant: const Gnf(100000),
        frais: const Gnf(2000),
        jour: b.aujourdhui,
        categorie: 'transport',
      ),
    );
    await b.ok(
      Transferer(
        id: 't1',
        source: 'banque',
        destination: 'om',
        montant: const Gnf(200000),
        frais: const Gnf(3000),
        jour: b.aujourdhui,
      ),
    );
    final p = (await bilans()).periodes.single;
    expect(p.depensesParCategorie['frais'], const Gnf(5000));
    expect(p.depensesParCategorie['transport'], const Gnf(100000));
  });

  test('paiements d’engagement et dépenses sur coffre : à part', () async {
    await b.salaire(5000000);
    await b.ok(
      b.depense(1500000, id: 'p1', lien: const LienEngagement('terrain')),
    );
    final p = (await bilans()).periodes.single;
    expect(p.paiementsEngagements, const Gnf(1500000));
    expect(p.depensesCourantes, Gnf.zero);
    expect(p.totalDepenses, const Gnf(1500000));
  });

  test('versement volontaire et autre revenu réparti : épargne', () async {
    await b.salaire(5000000);
    await b.ok(
      const VerserDansCoffre(id: 'v1', coffre: 'mt07', montant: Gnf(200000)),
    );
    await b.ok(
      SaisirRevenu(
        id: 'r2',
        compte: 'banque',
        montant: const Gnf(1000000),
        jour: b.aujourdhui,
        nature: NatureRevenu.autre,
        repartition: const {'mt07': 30},
      ),
    );
    final p = (await bilans()).periodes.single;
    expect(p.revenus, const Gnf(6000000));
    expect(p.epargne, const Gnf(1000000 + 200000 + 300000));
  });

  test('opérations annulées : exclues du bilan', () async {
    await b.salaire(5000000);
    final e = await b.ok(b.depense(300000, id: 'd1'));
    await b.ok(Annuler(e.single.sequence, 'doublon'));
    final p = (await bilans()).periodes.single;
    expect(p.depensesParCategorie, isEmpty);
  });

  group('Dépassements et déblocages (R4) : jamais effacés', () {
    test('dépassement de plafond : catégorie, plafond, motif, voie', () async {
      await b.salaire(5000000);
      await b.ok(
        b.depense(450000, id: 'd1', categorie: 'transport'),
        d: const DeblocageUrgence(motif: 'taxi hôpital'),
      );
      final p = (await bilans()).periodes.single;
      final d = p.deblocages.single;
      expect(d.voie, VoieDeblocage.urgence);
      expect(d.motif, 'taxi hôpital');
      expect(d.jour, b.aujourdhui);
      final dep = p.depassements.single;
      expect(dep.categorie, 'transport');
      expect(dep.plafond, const Gnf(400000));
      expect(dep.totalApres, const Gnf(450000));
    });

    test('déblocage de coffre : montant sorti et motif restent', () async {
      await b.salaire(5000000);
      await b.ok(
        const DebloquerCoffre(id: 'k1', coffre: 'mt07', montant: Gnf(200000)),
        d: const DeblocageUrgence(motif: 'réparation'),
      );
      final p = (await bilans()).periodes.single;
      expect(p.deblocagesCoffres, const Gnf(200000));
      expect(p.deblocages.single.besoins.single, isA<RetraitCoffre>());
      expect(p.depassements, isEmpty);
    });

    test('dépense en dépassement annulée : le déblocage reste tracé', () async {
      await b.salaire(5000000);
      final e = await b.ok(
        b.depense(450000, id: 'd1', categorie: 'transport'),
        d: const DeblocageUrgence(motif: 'taxi'),
      );
      await b.ok(Annuler(e.last.sequence, 'erreur'));
      final p = (await bilans()).periodes.single;
      expect(p.depensesParCategorie, isEmpty);
      expect(p.deblocages, hasLength(1));
      expect(p.depassements, hasLength(1));
    });
  });

  test(
    'clôture : période suivante, versement de fin de période en épargne',
    () async {
      await b.salaire(5000000);
      await b.ok(b.depense(300000, id: 'd1'));
      b.allerAu(Jour(2026, 12, 26));
      await b.rouvrir(); // clôture du 25 décembre
      final r = await bilans();
      expect(r.periodes.map((p) => p.debut), [
        Jour(2026, 11, 25),
        Jour(2026, 12, 25),
      ]);
      final close = r.periodes.first;
      expect(close.fin, Jour(2026, 12, 25));
      // Disponible non dépensé (Q4) : 2 000 000 − 300 000 versé au coffre.
      expect(close.epargne, const Gnf(1000000 + 1700000));
      expect(r.periodes.last.revenus, Gnf.zero);
    },
  );

  test('revenu après la clôture : compté dans la nouvelle période', () async {
    b.allerAu(Jour(2026, 12, 26));
    await b.rouvrir();
    await b.salaire(5000000, id: 's2');
    final r = await bilans();
    expect(r.periodes.last.revenus, const Gnf(5000000));
    expect(r.periodes.first.revenus, Gnf.zero);
  });

  test('derniers(12) : au plus 12 périodes, les plus récentes', () async {
    for (var m = 1; m <= 14; m++) {
      b.allerAu(Jour.borne(2027, m, 26));
      await b.rouvrir();
    }
    final r = await bilans();
    expect(r.periodes, hasLength(16));
    final d = r.derniers(12);
    expect(d, hasLength(12));
    expect(d.last.debut, Jour(2028, 2, 25));
    expect(d.first.debut, Jour(2027, 3, 25));
    expect(r.periode('2027-03-25'), same(d.first));
    expect(r.periode('1999-01-01'), isNull);
  });

  test('journal vide : aucune période', () {
    expect(Bilans.calculer(const []).periodes, isEmpty);
  });

  test('Besoin relu depuis le journal (forme aller-retour)', () {
    const besoins = <Besoin>[
      DepassementPlafond('alim', Gnf(1), Gnf(2)),
      DisponibleInsuffisant(Gnf(3)),
      RetraitCoffre('k', Gnf(4), Gnf(5)),
      HaussePlafondImmediate('alim', Gnf(6), Gnf(7)),
      AssouplissementCoffre('k'),
      AnnulationProtegee(9),
      RemplacementSansAncienne(),
    ];
    for (final x in besoins) {
      expect(
        Besoin.depuisDonnees(x.versDonnees())!.versDonnees(),
        x.versDonnees(),
      );
    }
    expect(Besoin.depuisDonnees(const {'type': 'inconnu'}), isNull);
  });
}
