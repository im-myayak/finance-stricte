import 'package:finance_domain/finance_domain.dart';
import 'package:finance_stricte/src/quotidien/ecran_rapports.dart';
import 'package:finance_stricte/src/quotidien/suivi.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'aides.dart';

/// Lot 5 : US-08 (échéances, rappels la veille) et US-09 (rapports).
void main() {
  late Banc b;
  setUp(() {
    b = Banc();
    b.sys.t = DateTime.utc(2026, 12, 9, 10);
  });

  Future<void> executer(MoteurRegles m, Commande c, {Deblocage? d}) async {
    final r = await m.executer(c, deblocage: d);
    expect(r, isA<Execute>(), reason: '$c : $r');
  }

  /// Banque, Alimentation, Maison (le 5) et Terrain (le 10), coffre ; un
  /// salaire de 5 000 000 si [salaire].
  Future<MoteurRegles> installer({bool salaire = true}) async {
    final m = await b.moteur();
    final jour = Jour.depuisInstant(b.sys.t);
    await executer(m, const Configurer(jourDePaie: 25, minimumEpargnePct: 20));
    await executer(
      m,
      const OuvrirCompte(
        id: 'banque',
        nom: 'Banque',
        type: TypeCompte.banque,
        soldeInitial: Gnf.zero,
      ),
    );
    await executer(
      m,
      const CreerCategorie(
        id: 'alim',
        nom: 'Alimentation',
        plafond: Gnf(1000000),
      ),
    );
    for (final (id, nom, montant, j) in [
      ('maison', 'Maison', 500000, 5),
      ('terrain', 'Terrain', 1500000, 10),
    ]) {
      await executer(
        m,
        CreerEngagement(
          id: id,
          nom: nom,
          montant: Gnf(montant),
          jourDuMois: j,
          compte: 'banque',
        ),
      );
    }
    await executer(
      m,
      CreerCoffre(
        id: 'mt07',
        nom: 'Moto MT-07',
        objectif: const Gnf(70000000),
        echeance: Jour(2032, 12, 31),
        versementMensuel: const Gnf(1000000),
      ),
    );
    await executer(m, const ChoisirCoffreFinDePeriode('mt07'));
    if (salaire) {
      await executer(
        m,
        SaisirRevenu(
          id: 's1',
          compte: 'banque',
          montant: const Gnf(5000000),
          jour: jour,
          nature: NatureRevenu.salaire,
        ),
      );
    }
    return m;
  }

  Future<void> ouvrirApp(WidgetTester tester) async {
    tester.view
      ..physicalSize = const Size(1200, 2400)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await b.acces().definirPremierPin('482913');
    await tester.pumpWidget(b.app());
    await attendre(tester);
    await taper(tester, '482913');
    await attendre(tester);
  }

  String nbsp(String s) => s.replaceAll(' ', ' ');

  group('Rappels à planifier', () {
    test('9 h passées : le rappel du jour n’est plus planifié', () async {
      final m = await installer();
      final r = rappelsAPlanifier(m.etat, b.sys.t);
      // Terrain le 10 : rappel le 9 à 9 h, déjà passé à 10 h.
      expect(r.first.titre, 'Échéance demain : Maison');
      expect(r.first.quand, DateTime.utc(2027, 1, 4, 9));
      expect(r.first.corps, '${nbsp('500 000 GNF')} à payer le 5 janv. 2027.');
    });

    test('avant 9 h : rappel du jour planifié', () async {
      final m = await installer();
      final r = rappelsAPlanifier(m.etat, DateTime.utc(2026, 12, 9, 8));
      expect(r.first.titre, 'Échéance demain : Terrain');
      expect(r.first.quand, DateTime.utc(2026, 12, 9, 9));
    });

    test('identifiant stable, 31 bits', () {
      expect(idRappel('maison|2027-01-05'), idRappel('maison|2027-01-05'));
      expect(
        idRappel('maison|2027-01-05'),
        isNot(idRappel('maison|2027-02-05')),
      );
      expect(idRappel('x'), lessThan(1 << 31));
    });

    test('au plus 60 rappels (limite iOS)', () async {
      final m = await installer(salaire: false);
      for (var i = 0; i < 40; i++) {
        await executer(
          m,
          CreerEngagement(
            id: 'e$i',
            nom: 'E$i',
            montant: const Gnf(1000),
            jourDuMois: 20,
            compte: 'banque',
          ),
        );
      }
      expect(rappelsAPlanifier(m.etat, b.sys.t), hasLength(maxRappels));
    });

    test('montantCourt : graduations lisibles', () {
      expect(montantCourt(0), '0');
      expect(montantCourt(800000), '800 k');
      expect(montantCourt(1500000), '1,5 M');
      expect(montantCourt(5000000), '5 M');
    });
  });

  testWidgets('US-08 : statut, paiement depuis l’écran, rappels replanifiés', (
    tester,
  ) async {
    await installer();
    await ouvrirApp(tester);
    expect(
      b.rappels.planifies.map((r) => r.titre),
      contains('Échéance demain : Maison'),
    );

    await tester.tap(find.text('Plus').first);
    await attendre(tester);
    await tester.tap(find.text('Engagements fixes'));
    await attendre(tester);
    expect(
      find.textContaining('Première échéance le 5 janv. 2027'),
      findsOneWidget,
    );

    // Notifications pas encore autorisées : on les demande.
    await tester.tap(find.text('Activer les rappels'));
    await attendre(tester);
    expect(b.rappels.demandes, 1);
    expect(find.text('Activer les rappels'), findsNothing);

    await tester.tap(find.text('Payer').first);
    await attendre(tester);
    await tester.tap(find.text('Enregistrer'));
    await attendre(tester);
    final derniere = b.journal.brut.last;
    expect(derniere.type, Ev.depense);
    expect(derniere.donnees['lien'], 'engagement');
    expect(derniere.donnees['lien_id'], 'maison');
    expect(derniere.donnees['montant'], 500000);

    expect(
      find.textContaining('Payé · prochaine le 5 févr. 2027'),
      findsOneWidget,
    );
    expect(
      b.rappels.planifies.where((r) => r.quand == DateTime.utc(2027, 1, 4, 9)),
      isEmpty,
    );
  });

  testWidgets('US-08 : échéance en retard signalée sur l’accueil', (
    tester,
  ) async {
    await installer();
    b.sys.t = DateTime.utc(2026, 12, 12, 10);
    await ouvrirApp(tester);
    expect(find.text('Terrain'), findsOneWidget);
    expect(
      find.text('En retard depuis le 10 déc. 2026 : ${nbsp('1 500 000 GNF')}'),
      findsOneWidget,
    );
  });

  testWidgets('US-09 : bilan du mois, dépassement tracé, 12 mois', (
    tester,
  ) async {
    final m = await installer();
    await executer(
      m,
      SaisirDepense(
        id: 'd1',
        compte: 'banque',
        montant: const Gnf(1100000),
        jour: Jour.depuisInstant(b.sys.t),
        categorie: 'alim',
      ),
      d: const DeblocageUrgence(motif: 'médicaments'),
    );
    await ouvrirApp(tester);
    await tester.tap(find.text('Bilan du mois'));
    await attendre(tester);
    expect(find.text('Rapports'), findsOneWidget);
    expect(find.text(nbsp('5 000 000 GNF')), findsOneWidget);
    expect(find.text('Alimentation · plafond dépassé'), findsOneWidget);
    expect(find.textContaining('urgence : médicaments'), findsOneWidget);
    expect(find.textContaining('Dépassement du plafond'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Voir les chiffres'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('12 derniers mois'), findsOneWidget);
    expect(find.byType(GraphiqueMensuel), findsOneWidget);
  });
}
