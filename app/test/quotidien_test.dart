import 'package:finance_domain/finance_domain.dart';
import 'package:finance_stricte/src/quotidien/ecran_confiance.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'aides.dart';

/// Lot 4 : parcours du quotidien, de l'écran au journal.
void main() {
  late Banc b;
  setUp(() => b = Banc());

  Future<void> executer(MoteurRegles m, Commande c, {Deblocage? d}) async {
    final r = await m.executer(c, deblocage: d);
    expect(r, isA<Execute>(), reason: '$c : $r');
  }

  /// Installation du CDC : banque, Orange Money, alimentation, frais,
  /// maison, terrain, coffre MT-07 ; salaire de 5 000 000 si [salaire].
  Future<void> installer({bool salaire = true}) async {
    final m = await b.moteur();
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
      const OuvrirCompte(
        id: 'om',
        nom: 'Orange Money',
        type: TypeCompte.mobileMoney,
        soldeInitial: Gnf(500000),
        operateur: 'Orange Money',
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
    await executer(
      m,
      const CreerCategorie(
        id: 'frais',
        nom: 'Frais',
        plafond: Gnf(50000),
        frais: true,
      ),
    );
    for (final (id, nom, montant) in [
      ('maison', 'Maison', 500000),
      ('terrain', 'Terrain', 1500000),
    ]) {
      await executer(
        m,
        CreerEngagement(
          id: id,
          nom: nom,
          montant: Gnf(montant),
          jourDuMois: 5,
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
        echeance: Jour(b.sys.t.year + 6, 1, 1),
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
          jour: Jour.depuisInstant(b.sys.t),
          nature: NatureRevenu.salaire,
        ),
      );
    }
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

  Future<void> onglet(WidgetTester tester, String nom) async {
    await tester.tap(find.text(nom).first);
    await attendre(tester);
  }

  /// Champ de texte portant ce libellé.
  Finder champ(String libelle) => find.descendant(
    of: find.ancestor(
      of: find.text(libelle),
      matching: find.byWidgetPredicate(
        (w) => w is TextField || w is TextFormField,
      ),
    ),
    matching: find.byType(EditableText),
  );

  String nbsp(String s) => s.replaceAll(' ', ' ');

  testWidgets('premiers réglages puis accueil et liste « à faire »', (
    tester,
  ) async {
    await ouvrirApp(tester);
    expect(find.text('Premiers réglages'), findsOneWidget);
    await tester.tap(find.text('Commencer'));
    await attendre(tester);
    expect(find.text('Disponible à dépenser'), findsOneWidget);
    expect(find.text('Avant le premier revenu'), findsOneWidget);
    final m = await b.moteur();
    expect(m.etat.jourDePaie, 25);
    expect(m.etat.minimumEpargneActuel, 20);
  });

  testWidgets('US-03 : revenu réparti par R1, résumé avant validation', (
    tester,
  ) async {
    await installer(salaire: false);
    await ouvrirApp(tester);
    await tester.tap(find.text('Revenu'));
    await attendre(tester);
    await tester.enterText(champ('Montant'), '5 000 000');
    await tester.tap(find.text('Voir la répartition'));
    await attendre(tester);
    expect(
      find.text('Répartition de ${nbsp('5 000 000 GNF')}'),
      findsOneWidget,
    );
    expect(find.text('Maison'), findsOneWidget);
    expect(find.text(nbsp('1 500 000 GNF')), findsOneWidget);
    expect(find.text(nbsp('2 000 000 GNF')), findsOneWidget);
    // Rien d'inscrit avant validation.
    expect(b.journal.brut.last.type, Ev.coffreFinDePeriode);
    await tester.tap(find.text('Valider'));
    await attendre(tester);
    expect(b.journal.brut.last.type, Ev.revenu);
    expect(find.text('Disponible à dépenser'), findsOneWidget);
    expect(find.text(nbsp('2 000 000 GNF')), findsOneWidget);
  });

  testWidgets('US-05 / R2 : dépassement refusé, urgence motivée, marqué', (
    tester,
  ) async {
    await installer();
    await ouvrirApp(tester);
    await tester.tap(find.text('Dépense'));
    await attendre(tester);
    await tester.enterText(champ('Montant'), '1100000');
    await tester.tap(find.text('Catégorie').last);
    await attendre(tester);
    await tester.tap(find.text('Alimentation').last);
    await attendre(tester);
    await tester.tap(find.text('Enregistrer'));
    await attendre(tester);
    expect(find.text('Déblocage nécessaire'), findsOneWidget);
    expect(find.textContaining('Dépassement du plafond'), findsOneWidget);

    // Motif obligatoire.
    await tester.tap(find.text('Débloquer'));
    await attendre(tester);
    expect(find.text(CodeRefus.motifObligatoire.libelle), findsOneWidget);
    await tester.enterText(champ('Motif'), 'médicaments');
    await tester.tap(find.text('Débloquer'));
    await attendre(tester);
    expect(find.text('Dépense enregistrée en dépassement.'), findsOneWidget);
    final brut = b.journal.brut;
    expect(brut[brut.length - 2].type, Ev.deblocageAccorde);
    expect(brut.last.donnees['depassement'], isTrue);

    await onglet(tester, 'Journal');
    expect(find.textContaining('DÉPASSEMENT'), findsOneWidget);
    await onglet(tester, 'Budget');
    expect(
      find.text('Plafond atteint : toute dépense passe par un déblocage.'),
      findsOneWidget,
    );
  });

  testWidgets('R4 : au-delà de l’urgence, seul le code de confiance', (
    tester,
  ) async {
    await installer();
    await b.designerMama();
    await ouvrirApp(tester);
    await onglet(tester, 'Coffres');
    expect(find.text('Moto MT-07'), findsOneWidget);
    await tester.tap(find.text('Moto MT-07'));
    await attendre(tester);
    await tester.tap(find.text('Débloquer de l’argent'));
    await attendre(tester);
    await tester.enterText(champ('Montant'), '600000');
    await tester.tap(find.text('Valider'));
    await attendre(tester);
    expect(find.text('Déblocage nécessaire'), findsOneWidget);
    // 600 000 sur 1 000 000 : plus de 25 %, pas d'urgence proposée.
    expect(find.text('Urgence'), findsNothing);
    expect(find.text('Code de Maman'), findsOneWidget);
    await tester.enterText(champ('Code à usage unique'), b.codeMama());
    await tester.enterText(champ('Motif'), 'réparation');
    await tester.tap(find.text('Débloquer'));
    await attendre(tester);
    final m = await b.moteur();
    expect(m.etat.coffres['mt07']!.solde, const Gnf(400000));
    expect(b.journal.brut.last.type, Ev.deblocageCoffre);
  });

  testWidgets('US-04 : modèle Mobile Money, frais en catégorie Frais', (
    tester,
  ) async {
    await installer();
    await ouvrirApp(tester);
    await tester.tap(find.text('Mobile Money').first);
    await attendre(tester);
    await tester.tap(find.text('Envoi d’argent'));
    await attendre(tester);
    await tester.enterText(champ('Montant'), '100 000');
    await tester.enterText(champ('Frais (lus sur le SMS)'), '2 000');
    await tester.tap(find.text('Catégorie').last);
    await attendre(tester);
    await tester.tap(find.text('Alimentation').last);
    await attendre(tester);
    await tester.tap(find.text('Enregistrer'));
    await attendre(tester);
    final d = b.journal.brut.last.donnees;
    expect(d['compte'], 'om');
    expect(d['frais'], 2000);
    expect(d['note'], 'Envoi d’argent Orange Money');
    final m = await b.moteur();
    expect(m.etat.comptes['om']!.solde, const Gnf(398000));
  });

  testWidgets('R5 : annulation depuis le journal, rien n’est effacé', (
    tester,
  ) async {
    await installer();
    final m = await b.moteur();
    await executer(
      m,
      SaisirDepense(
        id: 'd1',
        compte: 'banque',
        montant: const Gnf(300000),
        jour: Jour.depuisInstant(b.sys.t),
        categorie: 'alim',
        note: 'marché',
      ),
    );
    await ouvrirApp(tester);
    await onglet(tester, 'Journal');
    final ligne = find.textContaining('(marché)');
    expect(ligne, findsOneWidget);
    await tester.tap(ligne);
    await attendre(tester);
    await tester.enterText(champ('Motif'), 'doublon');
    await tester.tap(find.text('Annuler l’opération'));
    await attendre(tester);
    expect(b.journal.brut.last.type, typeAnnulation);
    expect(find.textContaining('(marché)'), findsOneWidget);
    expect(find.textContaining('· annulée'), findsOneWidget);
  });

  testWidgets('personne de confiance : QR code puis premier code', (
    tester,
  ) async {
    await installer();
    await ouvrirApp(tester);
    await onglet(tester, 'Plus');
    await tester.tap(find.text('Personne de confiance'));
    await attendre(tester);
    await tester.enterText(champ('Nom du proche'), 'Maman');
    await tester.tap(find.text('Afficher le QR code'));
    await attendre(tester);
    expect(find.bySemanticsLabel('QR code d’enrôlement'), findsOneWidget);
    final cle = b.coffre.valeurs.keys.singleWhere(
      (k) => k.startsWith('confiance.secret.'),
    );
    final hexa = b.coffre.valeurs[cle]!;
    final secret = [
      for (var i = 0; i < hexa.length; i += 2)
        int.parse(hexa.substring(i, i + 2), radix: 16),
    ];
    await tester.enterText(
      champ('Code affiché sur son téléphone'),
      VerificateurTotp.code(secret, VerificateurTotp.pasA(b.sys.t)),
    );
    await tester.tap(find.text('Confirmer'));
    await attendre(tester, 30);
    final m = await b.moteur();
    expect(m.etat.personnesDeConfiance.single.nom, 'Maman');
    expect(find.text('Maman'), findsOneWidget);
  });

  testWidgets('US-02 : ouvrir un compte, solde total', (tester) async {
    await installer();
    await ouvrirApp(tester);
    await onglet(tester, 'Plus');
    await tester.tap(find.text('Comptes'));
    await attendre(tester);
    await tester.tap(find.text('Nouveau compte'));
    await attendre(tester);
    await tester.enterText(champ('Nom'), 'Poche');
    await tester.enterText(champ('Solde de départ'), '25 000');
    await tester.tap(find.text('Ouvrir'));
    await attendre(tester, 30);
    expect(find.text('Poche'), findsOneWidget);
    // 5 000 000 + 500 000 + 25 000
    expect(find.text(nbsp('5 525 000 GNF')), findsOneWidget);
  });

  test('clé TOTP en base32 (RFC 4648)', () {
    expect(base32('foobar'.codeUnits), 'MZXW 6YTB OI');
    expect(
      uriTotp('Maman', 'foobar'.codeUnits),
      'otpauth://totp/Finance%20stricte:Maman?secret=MZXW6YTBOI'
      '&issuer=Finance%20stricte&algorithm=SHA1&digits=6&period=30',
    );
  });
}
