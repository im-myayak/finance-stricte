import 'package:finance_domain/finance_domain.dart';
import 'package:test/test.dart';

import '../regles/banc.dart';

/// US-08 : suivre mes échéances fixes. Statut payé / en retard et rappel
/// la veille. Banc : 9 décembre 2026 ; Maison le 5 (500 000), Terrain le 10
/// (1 500 000), créés le 9 décembre.
void main() {
  late Banc b;
  setUp(() async {
    b = await Banc.creer();
    await b.installer();
  });

  Engagement g(String id) => b.etat.engagements[id]!;
  StatutEcheances statut(String id) => statutEcheances(g(id), b.aujourdhui);

  Future<void> payer(String id, int montant, {String op = 'p1'}) =>
      b.ok(b.depense(montant, id: op, lien: LienEngagement(id)));

  group('Échéances d’un engagement', () {
    test('première échéance : le jour du mois qui suit la création', () {
      expect(statut('terrain').prochaine, Jour(2026, 12, 10));
      expect(statut('maison').prochaine, Jour(2027, 1, 5));
    });

    test('rien d’échu : à venir', () {
      expect(statut('terrain').etat, EtatEcheance.aVenir);
      expect(statut('terrain').resteDu, Gnf.zero);
    });

    test('jour de l’échéance non payée : à payer aujourd’hui', () {
      b.allerAu(Jour(2026, 12, 10));
      expect(statut('terrain').etat, EtatEcheance.aPayerAujourdhui);
      expect(statut('terrain').resteDu, const Gnf(1500000));
    });

    test('lendemain sans paiement : en retard', () {
      b.allerAu(Jour(2026, 12, 11));
      final s = statut('terrain');
      expect(s.etat, EtatEcheance.enRetard);
      expect(s.prochaine, Jour(2026, 12, 10));
      expect(s.echeancesEnRetard, 1);
      expect(s.resteDu, const Gnf(1500000));
    });

    test('payé en entier : payé, la prochaine passe au mois suivant', () async {
      await b.salaire(5000000);
      await payer('terrain', 1500000);
      b.allerAu(Jour(2026, 12, 11));
      final s = statut('terrain');
      expect(s.etat, EtatEcheance.paye);
      expect(s.prochaine, Jour(2027, 1, 10));
      expect(s.resteDu, Gnf.zero);
    });

    test(
      'payé d’avance (avant l’échéance) : compte pour cette échéance',
      () async {
        await b.salaire(5000000);
        await payer('maison', 500000);
        expect(statut('maison').etat, EtatEcheance.paye);
        expect(statut('maison').prochaine, Jour(2027, 2, 5));
      },
    );

    test('paiement partiel : en retard pour le reste', () async {
      await b.salaire(5000000);
      await payer('terrain', 1000000);
      b.allerAu(Jour(2026, 12, 12));
      final s = statut('terrain');
      expect(s.etat, EtatEcheance.enRetard);
      expect(s.resteDu, const Gnf(500000));
    });

    test('plusieurs mois de retard : cumulés', () async {
      b.allerAu(Jour(2027, 2, 11));
      final s = statut('terrain');
      expect(s.echeancesEnRetard, 3);
      expect(s.resteDu, const Gnf(4500000));
      expect(s.prochaine, Jour(2026, 12, 10));
    });

    test('paiement annulé : l’échéance redevient due', () async {
      await b.salaire(5000000);
      final e = await b.ok(
        b.depense(1500000, id: 'p1', lien: const LienEngagement('terrain')),
      );
      await b.ok(Annuler(e.single.sequence, 'erreur de saisie'));
      b.allerAu(Jour(2026, 12, 11));
      expect(statut('terrain').etat, EtatEcheance.enRetard);
      await b.verifierRejeu();
      expect(statut('terrain').etat, EtatEcheance.enRetard);
    });

    test('total payé reconstruit au rejeu du journal', () async {
      await b.salaire(5000000);
      await payer('terrain', 1500000);
      await b.verifierRejeu();
      expect(g('terrain').totalPaye, const Gnf(1500000));
    });

    test('jour 31 ramené au dernier jour des mois courts', () async {
      await b.ok(
        const CreerEngagement(
          id: 'ecole',
          nom: 'École',
          montant: Gnf(100000),
          jourDuMois: 31,
          compte: 'banque',
        ),
      );
      b.allerAu(Jour(2027, 2, 1));
      // 31 décembre payé ? Non : en retard, suivant le 31 janvier.
      expect(statut('ecole').echeancesEnRetard, 2);
      b.allerAu(Jour(2027, 3, 1));
      expect(statut('ecole').echeancesEnRetard, 3); // + 28 février
    });

    test('engagement arrêté : plus d’échéance après l’arrêt', () async {
      await b.salaire(5000000);
      await payer('terrain', 1500000);
      await b.ok(const ArreterEngagement('terrain'));
      final arret = g('terrain').arreteLe!;
      expect(arret, Jour(2026, 12, 25));
      b.allerAu(Jour(2027, 3, 1));
      expect(statut('terrain').etat, EtatEcheance.termine);
      expect(statut('terrain').prochaine, isNull);
    });

    test(
      'engagement arrêté avec une échéance impayée : reste en retard',
      () async {
        await b.ok(const ArreterEngagement('terrain'));
        b.allerAu(Jour(2027, 3, 1));
        final s = statut('terrain');
        expect(s.etat, EtatEcheance.enRetard);
        expect(s.echeancesEnRetard, 1);
      },
    );
  });

  group('Rappels la veille', () {
    test('un rappel par échéance non couverte, la veille', () {
      final r = rappelsEcheances(b.etat, b.aujourdhui, horizonJours: 40);
      expect(
        [for (final x in r) '${x.engagement} ${x.echeance} ${x.jour}'],
        [
          'terrain 2026-12-10 2026-12-09',
          'maison 2027-01-05 2027-01-04',
          'terrain 2027-01-10 2027-01-09',
        ],
      );
    });

    test('échéance déjà payée : pas de rappel', () async {
      await b.salaire(5000000);
      await payer('terrain', 1500000);
      final r = rappelsEcheances(b.etat, b.aujourdhui, horizonJours: 40);
      expect(
        [for (final x in r) '${x.engagement} ${x.echeance}'],
        ['maison 2027-01-05', 'terrain 2027-01-10'],
      );
    });

    test('paiement partiel : le rappel porte le reste à payer', () async {
      await b.salaire(5000000);
      await payer('maison', 200000);
      final r = rappelsEcheances(b.etat, b.aujourdhui, horizonJours: 70);
      final maison = r.where((x) => x.engagement == 'maison').toList();
      expect(maison.first.echeance, Jour(2027, 1, 5));
      expect(maison.first.montant, const Gnf(300000));
      expect(maison[1].montant, const Gnf(500000));
    });

    test('rappel de la veille déjà passé : non planifié', () {
      b.allerAu(Jour(2026, 12, 10));
      final r = rappelsEcheances(b.etat, b.aujourdhui, horizonJours: 30);
      expect(r.map((x) => x.echeance), isNot(contains(Jour(2026, 12, 10))));
    });

    test('échéance en retard : pas de rappel « demain »', () {
      b.allerAu(Jour(2026, 12, 20));
      final r = rappelsEcheances(b.etat, b.aujourdhui, horizonJours: 30);
      expect(
        [for (final x in r) '${x.engagement} ${x.echeance}'],
        ['maison 2027-01-05', 'terrain 2027-01-10'],
      );
    });

    test('engagement arrêté : aucun rappel après l’arrêt', () async {
      await b.ok(const ArreterEngagement('maison'));
      final r = rappelsEcheances(b.etat, b.aujourdhui, horizonJours: 90);
      expect(r.where((x) => x.engagement == 'maison'), isEmpty);
    });

    test('identifiant stable et distinct par échéance', () {
      final r = rappelsEcheances(b.etat, b.aujourdhui, horizonJours: 90);
      expect(r.map((x) => x.cle).toSet(), hasLength(r.length));
      final r2 = rappelsEcheances(b.etat, b.aujourdhui, horizonJours: 90);
      expect(r2.map((x) => x.cle), r.map((x) => x.cle));
    });

    test('horizon négatif refusé', () {
      expect(
        () => rappelsEcheances(b.etat, b.aujourdhui, horizonJours: -1),
        throwsArgumentError,
      );
    });
  });
}
