import 'package:finance_domain/finance_domain.dart';
import 'package:test/test.dart';

import 'banc.dart';

void main() {
  late Banc b;
  setUp(() async {
    b = await Banc.creer();
    await b.installer();
  });

  group('R1 — épargne d’abord (salaire)', () {
    test('exemple du CDC : 5 000 000 → maison, terrain, MT-07, disponible 2 000 000', () async {
      final e = (await b.salaire(5000000)).single;
      expect(e.type, Ev.revenu);
      expect(b.etat.engagements['maison']!.reserve, const Gnf(500000));
      expect(b.etat.engagements['terrain']!.reserve, const Gnf(1500000));
      expect(b.coffre('mt07'), const Gnf(1000000));
      expect(b.disponible, const Gnf(2000000));
      expect(b.solde('banque'), const Gnf(5000000));
      // La répartition est inscrite telle quelle au journal.
      expect(e.donnees['disponible'], 2000000);
      expect(e.donnees['allocations'], hasLength(3));
      await b.verifierRejeu();
    });

    test(
      'Q1 : un second salaire dans la période ne prélève pas deux fois',
      () async {
        await b.salaire(5000000);
        await b.salaire(1000000, id: 's2');
        expect(b.coffre('mt07'), const Gnf(1000000));
        expect(b.disponible, const Gnf(3000000));
      },
    );

    test('Q2 : revenu insuffisant → engagements d’abord, manque reporté, disponible 0', () async {
      await b.salaire(1200000);
      expect(b.etat.engagements['maison']!.reserve, const Gnf(500000));
      expect(b.etat.engagements['terrain']!.reserve, const Gnf(700000));
      expect(b.coffre('mt07'), Gnf.zero);
      expect(b.disponible, Gnf.zero);
      expect(b.etat.arrieresEngagements['terrain'], const Gnf(800000));
      expect(b.etat.arrieresCoffres['mt07'], const Gnf(1000000));
      expect(b.etat.totalArrieres, const Gnf(1800000));

      // Le revenu suivant (même hors salaire) paie d'abord les dus.
      await b.ok(
        SaisirRevenu(
          id: 'prime',
          compte: 'banque',
          montant: const Gnf(2000000),
          jour: b.aujourdhui,
          nature: NatureRevenu.autre,
          repartition: const {'mt07': 20},
        ),
      );
      expect(b.etat.engagements['terrain']!.reserve, const Gnf(1500000));
      expect(b.coffre('mt07'), const Gnf(1000000) + const Gnf(40000));
      expect(b.etat.totalArrieres, Gnf.zero);
      expect(b.disponible, const Gnf(160000));
      await b.verifierRejeu();
    });

    test('Q2 : dus remboursés partiellement', () async {
      await b.salaire(500000);
      await b.salaire(1000000, id: 's2');
      // s2 : 1 500 000 de dus terrain → 1 000 000 payés, aucun nouveau prélèvement.
      expect(b.etat.arrieresEngagements['terrain'], const Gnf(500000));
      expect(b.etat.arrieresCoffres['mt07'], const Gnf(1000000));
      expect(b.disponible, Gnf.zero);
    });

    test('le versement du coffre ne dépasse pas l’objectif', () async {
      await b.ok(
        CreerCoffre(
          id: 'tel',
          nom: 'Téléphone',
          objectif: const Gnf(300000),
          echeance: Jour(2027, 6, 1),
          versementMensuel: const Gnf(1000000),
        ),
      );
      await b.salaire(5000000);
      expect(b.coffre('tel'), const Gnf(300000));
      expect(b.etat.coffres['tel']!.aTerme, isTrue);
      expect(b.disponible, const Gnf(1700000));
    });

    test('un salaire refuse une répartition manuelle', () async {
      await b.refus(
        SaisirRevenu(
          id: 's',
          compte: 'banque',
          montant: const Gnf(100),
          jour: b.aujourdhui,
          nature: NatureRevenu.salaire,
          repartition: const {'mt07': 50},
        ),
        CodeRefus.repartitionInvalide,
      );
    });

    test(
      'engagement arrêté : plus réservé à partir de la période suivante',
      () async {
        await b.ok(const ArreterEngagement('terrain'));
        await b.refus(
          const ArreterEngagement('terrain'),
          CodeRefus.engagementInconnu,
        );
        await b.refus(
          const ArreterEngagement('x'),
          CodeRefus.engagementInconnu,
        );
        await b.salaire(5000000);
        expect(b.etat.engagements['terrain']!.reserve, const Gnf(1500000));
        b.allerAu(Jour(2026, 12, 26));
        await b.salaire(5000000, id: 's2');
        expect(b.etat.engagements['terrain']!.reserve, const Gnf(1500000));
        expect(b.etat.engagements['maison']!.reserve, const Gnf(1000000));
      },
    );
  });

  group('R1 — revenus hors salaire (Q1, Q3 bis)', () {
    SaisirRevenu autre(
      Map<String, int> rep, {
      int montant = 1000000,
      String id = 'r',
    }) => SaisirRevenu(
      id: id,
      compte: 'cash',
      montant: Gnf(montant),
      jour: b.aujourdhui,
      nature: NatureRevenu.autre,
      repartition: rep,
      note: 'vente',
    );

    test('l’utilisateur répartit, au moins 20 % en coffre', () async {
      await b.ok(
        CreerCoffre(
          id: 'urgence',
          nom: 'Fonds d’urgence',
          objectif: const Gnf(10000000),
          echeance: Jour(2028, 1, 1),
          versementMensuel: const Gnf(100000),
        ),
      );
      await b.ok(autre({'mt07': 15, 'urgence': 10}));
      expect(b.coffre('mt07'), const Gnf(150000));
      expect(b.coffre('urgence'), const Gnf(100000));
      expect(b.disponible, const Gnf(750000));
      // Les engagements du mois ne sont pas prélevés par un revenu hors salaire.
      expect(b.etat.engagements['maison']!.reserve, Gnf.zero);
    });

    test('épargne arrondie vers le haut', () async {
      await b.ok(autre({'mt07': 33}, montant: 1001));
      expect(b.coffre('mt07'), const Gnf(331));
      expect(b.disponible, const Gnf(670));
    });

    test('100 % en coffre', () async {
      await b.ok(autre({'mt07': 100}, montant: 999));
      expect(b.coffre('mt07'), const Gnf(999));
      expect(b.disponible, Gnf.zero);
    });

    test(
      'sous le minimum, sans coffre, pourcentages invalides : refusé',
      () async {
        await b.refus(
          autre({'mt07': 19}),
          CodeRefus.epargneMinimaleNonRespectee,
        );
        await b.refus(autre({}), CodeRefus.epargneMinimaleNonRespectee);
        await b.refus(autre({'mt07': 0}), CodeRefus.pourcentageInvalide);
        await b.refus(autre({'mt07': 101}), CodeRefus.pourcentageInvalide);
        await b.refus(autre({'x': 50}), CodeRefus.coffreInconnu);
        await b.ok(
          CreerCoffre(
            id: 'b',
            nom: 'B',
            objectif: const Gnf(1),
            echeance: Jour(2027, 1, 1),
            versementMensuel: const Gnf(1),
          ),
        );
        await b.refus(
          autre({'mt07': 60, 'b': 50}),
          CodeRefus.pourcentageInvalide,
        );
      },
    );

    test('coffre à terme refusé comme destination', () async {
      await b.ok(
        CreerCoffre(
          id: 'petit',
          nom: 'Petit',
          objectif: const Gnf(10),
          echeance: Jour(2027, 1, 1),
          versementMensuel: const Gnf(10),
        ),
      );
      await b.salaire(5000000);
      await b.refus(autre({'petit': 50}), CodeRefus.coffreATerme);
    });

    test(
      'minimum relevé tout de suite, baissé à la période suivante',
      () async {
        await b.ok(const ModifierMinimumEpargne(30));
        await b.refus(
          autre({'mt07': 25}),
          CodeRefus.epargneMinimaleNonRespectee,
        );
        await b.ok(const ModifierMinimumEpargne(10));
        await b.refus(
          autre({'mt07': 25}),
          CodeRefus.epargneMinimaleNonRespectee,
        );
        b.allerAu(Jour(2026, 12, 26));
        await b.ok(autre({'mt07': 10}));
        expect(b.etat.minimumEpargneActuel, 10);
      },
    );

    test('le minimum ne descend jamais à 0', () async {
      await b.refus(
        const ModifierMinimumEpargne(0),
        CodeRefus.pourcentageInvalide,
      );
    });
  });

  group('R1 — contrôles de saisie', () {
    test('montant, compte, date, identifiant', () async {
      SaisirRevenu r({
        String id = 'r',
        String compte = 'banque',
        int montant = 10,
        Jour? jour,
      }) => SaisirRevenu(
        id: id,
        compte: compte,
        montant: Gnf(montant),
        jour: jour ?? b.aujourdhui,
        nature: NatureRevenu.salaire,
      );
      await b.refus(r(montant: 0), CodeRefus.montantInvalide);
      await b.refus(r(compte: 'x'), CodeRefus.compteInconnu);
      await b.refus(
        r(jour: b.aujourdhui.ajouterJours(1)),
        CodeRefus.dateFuture,
      );
      await b.refus(r(jour: Jour(2026, 11, 24)), CodeRefus.periodeCloturee);
      await b.refus(r(id: ''), CodeRefus.identifiantDejaUtilise);
      await b.ok(r(jour: Jour(2026, 11, 25)));
      await b.refus(r(), CodeRefus.identifiantDejaUtilise);
    });

    test('sans coffre de fin de période, aucun revenu', () async {
      final b2 = await Banc.creer();
      await b2.ok(const Configurer(jourDePaie: 25, minimumEpargnePct: 20));
      await b2.ok(
        const OuvrirCompte(
          id: 'c',
          nom: 'C',
          type: TypeCompte.banque,
          soldeInitial: Gnf.zero,
        ),
      );
      await b2.refus(
        SaisirRevenu(
          id: 'r',
          compte: 'c',
          montant: const Gnf(1),
          jour: b2.aujourdhui,
          nature: NatureRevenu.salaire,
        ),
        CodeRefus.coffreFinDePeriodeAbsent,
      );
    });
  });
}
