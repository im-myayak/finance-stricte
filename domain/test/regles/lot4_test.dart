import 'package:finance_domain/finance_domain.dart';
import 'package:test/test.dart';

import 'banc.dart';

/// Lot 4 : ce que les écrans du quotidien demandent au moteur.
void main() {
  late Banc b;
  setUp(() async {
    b = await Banc.creer();
    await b.installer();
    await b.salaire(5000000); // disponible 2 000 000
  });

  SaisirDepense momo(
    int montant, {
    int frais = 0,
    String id = 'm1',
    String categorie = 'transport',
  }) => SaisirDepense(
    id: id,
    compte: 'banque',
    montant: Gnf(montant),
    frais: Gnf(frais),
    jour: b.aujourdhui,
    categorie: categorie,
  );

  group('US-04 — dépense avec frais (modèles Mobile Money)', () {
    test('frais comptés en catégorie Frais, sur le compte et le '
        'disponible', () async {
      final e = (await b.ok(momo(100000, frais: 5000))).single;
      expect(e.donnees['frais'], 5000);
      expect(e.donnees['categorie_frais'], 'frais');
      final p = b.etat.periodeOuverte!;
      expect(b.etat.depenseCategorie('transport', p), const Gnf(100000));
      expect(b.etat.depenseCategorie('frais', p), const Gnf(5000));
      expect(b.solde('banque'), const Gnf(4895000));
      expect(b.disponible, const Gnf(1895000));
      await b.verifierRejeu();
    });

    test('frais au-delà du plafond Frais : déblocage R2', () async {
      final r = await b.bloque(momo(100000, frais: 60000));
      final besoin = r.besoins.single as DepassementPlafond;
      expect(besoin.categorie, 'frais');
      expect(besoin.totalApres, const Gnf(60000));
    });

    test('catégorie Frais elle-même : un seul total, frais compris', () async {
      final r = await b.bloque(momo(40000, frais: 20000, categorie: 'frais'));
      final besoin = r.besoins.single as DepassementPlafond;
      expect(besoin.totalApres, const Gnf(60000));
    });

    test('Q18 et disponible : frais compris', () async {
      await b.refus(
        SaisirDepense(
          id: 'm',
          compte: 'cash',
          montant: const Gnf(100000),
          frais: const Gnf(1),
          jour: b.aujourdhui,
          categorie: 'transport',
        ),
        CodeRefus.soldeInsuffisant,
      );
      await b.ok(b.depense(1000000));
      await b.ok(b.depense(400000, id: 'd2', categorie: 'transport'));
      b.allerAu(b.etat.periodeOuverte!.fin);
      // Nouvelle période sans salaire : disponible nul.
      final r = await b.bloque(momo(1, frais: 1, id: 'm2'));
      expect(
        r.besoins.whereType<DisponibleInsuffisant>().single.manque,
        const Gnf(2),
      );
    });

    test('contrôles des frais', () async {
      await b.refus(momo(1000, frais: -1), CodeRefus.montantInvalide);
      await b.ok(const ArchiverCategorie('frais'));
      await b.refus(momo(1000, frais: 1), CodeRefus.categorieFraisAbsente);
      await b.ok(momo(1000)); // sans frais : la catégorie Frais est inutile
    });

    test('annulation : montant et frais restitués', () async {
      final e = (await b.ok(momo(100000, frais: 5000))).single;
      await b.ok(Annuler(e.sequence, 'erreur de saisie'));
      final p = b.etat.periodeOuverte!;
      expect(b.etat.depenseCategorie('frais', p), Gnf.zero);
      expect(b.solde('banque'), const Gnf(5000000));
      expect(b.disponible, const Gnf(2000000));
      await b.verifierRejeu();
    });
  });

  group('US-03 — aperçu avant validation', () {
    test('le revenu est réparti sans rien inscrire', () async {
      final avant = b.etat.derniereSequence;
      final d = await b.moteur.simuler(
        SaisirRevenu(
          id: 'r2',
          compte: 'banque',
          montant: const Gnf(1000000),
          jour: b.aujourdhui,
          nature: NatureRevenu.autre,
          repartition: const {'mt07': 30},
        ),
      );
      final op = (d as Acceptee).operations.single;
      expect(op.type, Ev.revenu);
      expect(op.donnees['disponible'], 700000);
      expect(b.etat.derniereSequence, avant);
      expect(b.solde('banque'), const Gnf(5000000));
    });

    test('refus et déblocage sont annoncés de la même façon', () async {
      expect(
        await b.moteur.simuler(b.depense(0)),
        isA<Refusee>().having(
          (r) => r.refus.code,
          'code',
          CodeRefus.montantInvalide,
        ),
      );
      expect(
        await b.moteur.simuler(b.depense(1100000)),
        isA<DeblocageRequis>(),
      );
    });

    test('horloge qui recule : refus', () async {
      b.avancer(const Duration(minutes: -10));
      final d = await b.moteur.simuler(b.depense(1));
      expect((d as Refusee).refus.code, CodeRefus.horlogeNonFiable);
    });
  });

  group('R5 — lecture du journal par l’interface', () {
    test('toutes les entrées, dans l’ordre', () async {
      final entrees = await b.moteur.journal().toList();
      expect(entrees.first.type, Ev.configuration);
      expect(entrees.last.type, Ev.revenu);
      expect(entrees.length, b.etat.derniereSequence);
    });
  });

  group('US-06 — versement mensuel calculé', () {
    test('MT-07 : 70 000 000 GNF en 70 mois', () {
      expect(
        versementMensuelCalcule(
          objectif: const Gnf(70000000),
          depuis: Jour(2026, 12, 9),
          echeance: Jour(2032, 10, 9),
        ),
        const Gnf(1000000),
      );
    });

    test('arrondi vers le haut, mois incomplet non compté', () {
      expect(
        versementMensuelCalcule(
          objectif: const Gnf(1000),
          depuis: Jour(2026, 12, 9),
          echeance: Jour(2027, 3, 8),
        ),
        const Gnf(500),
      );
      expect(
        versementMensuelCalcule(
          objectif: const Gnf(1000),
          depuis: Jour(2026, 12, 9),
          echeance: Jour(2027, 3, 9),
        ),
        const Gnf(334),
      );
    });

    test('échéance proche : un mois ; objectif déjà atteint : rien', () {
      expect(
        versementMensuelCalcule(
          objectif: const Gnf(1000),
          depuis: Jour(2026, 12, 9),
          echeance: Jour(2026, 12, 20),
        ),
        const Gnf(1000),
      );
      expect(
        versementMensuelCalcule(
          objectif: const Gnf(1000),
          deja: const Gnf(1000),
          depuis: Jour(2026, 12, 9),
          echeance: Jour(2027, 12, 20),
        ),
        Gnf.zero,
      );
    });
  });
}
