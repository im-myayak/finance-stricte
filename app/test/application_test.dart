import 'package:finance_data/finance_data.dart';
import 'package:finance_domain/finance_domain.dart';
import 'package:flutter/widgets.dart';
import 'package:finance_stricte/src/quotidien/ecran_principal.dart';
import 'package:flutter_test/flutter_test.dart';

import 'aides.dart';

void main() {
  late Banc b;
  setUp(() => b = Banc());

  Future<void> demarrer(WidgetTester tester) async {
    await tester.pumpWidget(b.app());
    await attendre(tester);
  }

  Future<void> definirPin() => b.acces().definirPremierPin('482913');

  group('Premier lancement (US-01)', () {
    testWidgets('bienvenue → code faible refusé → confirmation → accueil', (
      tester,
    ) async {
      await demarrer(tester);
      expect(find.text('Créer mon code'), findsOneWidget);
      expect(find.text('Restaurer une sauvegarde'), findsOneWidget);

      await tester.tap(find.text('Créer mon code'));
      await attendre(tester);
      await taper(tester, '123456');
      expect(find.text(RaisonPinRefuse.suite.libelle), findsOneWidget);

      await taper(tester, '482913');
      expect(find.text('Saisissez-le une seconde fois.'), findsOneWidget);
      await taper(tester, '482914');
      expect(
        find.text('Les deux codes diffèrent. Recommencez.'),
        findsOneWidget,
      );

      await taper(tester, '482913');
      await taper(tester, '482913');
      await attendre(tester);
      expect(find.byType(EcranPrincipal), findsOneWidget);
      expect(await b.acces().pinDefini(), isTrue);
      expect(b.coffre.valeurs.values.join(), isNot(contains('482913')));
    });

    testWidgets('biométrie proposée si disponible, puis active', (
      tester,
    ) async {
      b.bio.presente = true;
      await demarrer(tester);
      await tester.tap(find.text('Créer mon code'));
      await attendre(tester);
      await taper(tester, '482913');
      await taper(tester, '482913');
      await attendre(tester);
      expect(find.text('Biométrie'), findsOneWidget);
      await tester.tap(find.text('Activer'));
      await attendre(tester);
      expect(await b.acces().biometrieActive(), isTrue);
      expect(find.byType(EcranPrincipal), findsOneWidget);
    });
  });

  group('Écran de verrouillage (US-01)', () {
    testWidgets('code faux puis bon code', (tester) async {
      await definirPin();
      await demarrer(tester);
      expect(find.text('Saisissez votre code'), findsOneWidget);
      await taper(tester, '000001');
      await attendre(tester);
      expect(
        find.text('Code incorrect. Encore 4 essais avant une attente.'),
        findsOneWidget,
      );
      await taper(tester, '482913');
      await attendre(tester);
      expect(find.text('Saisissez votre code'), findsNothing);
      expect(find.byType(EcranPrincipal), findsOneWidget);
    });

    testWidgets('5 échecs : attente affichée, pavé inactif', (tester) async {
      await definirPin();
      await demarrer(tester);
      for (var i = 0; i < 5; i++) {
        await taper(tester, '000001');
        await attendre(tester);
      }
      expect(
        find.textContaining('Trop d’essais. Réessayez dans'),
        findsOneWidget,
      );
      await taper(tester, '482913');
      await attendre(tester);
      expect(find.text('Saisissez votre code'), findsOneWidget);
    });

    testWidgets('attente déjà en cours au démarrage', (tester) async {
      await definirPin();
      final a = b.acces();
      for (var i = 0; i < 5; i++) {
        await a.verifierPin('000001');
      }
      await demarrer(tester);
      expect(find.textContaining('Trop d’essais'), findsOneWidget);
    });

    testWidgets('biométrie active : proposée d’emblée', (tester) async {
      await definirPin();
      b.bio.presente = true;
      await b.acces().activerBiometrie();
      await demarrer(tester);
      expect(find.byType(EcranPrincipal), findsOneWidget);
      expect(find.text('Saisissez votre code'), findsNothing);
    });

    testWidgets('biométrie refusée : le code reste demandé', (tester) async {
      await definirPin();
      b.bio.presente = true;
      await b.acces().activerBiometrie();
      b.bio.accepte = false;
      await demarrer(tester);
      expect(find.text('Saisissez votre code'), findsOneWidget);
      expect(find.text('Utiliser la biométrie'), findsOneWidget);
    });
  });

  group('Arrière-plan', () {
    Future<void> ouvrir(WidgetTester tester) async {
      await definirPin();
      await demarrer(tester);
      await taper(tester, '482913');
      await attendre(tester);
    }

    testWidgets('contenu masqué dès que l’app perd le premier plan', (
      tester,
    ) async {
      await ouvrir(tester);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      expect(
        find.byKey(const ValueKey('voile-confidentialite')),
        findsOneWidget,
      );
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(find.byKey(const ValueKey('voile-confidentialite')), findsNothing);
      expect(find.byType(EcranPrincipal), findsOneWidget);
    });

    testWidgets('verrouillage après 60 s, pas avant', (tester) async {
      await ouvrir(tester);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      b.monotone += const Duration(seconds: 59);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await attendre(tester);
      expect(find.text('Saisissez votre code'), findsNothing);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      b.monotone += const Duration(seconds: 60);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await attendre(tester);
      expect(find.text('Saisissez votre code'), findsOneWidget);
      expect(find.byType(EcranPrincipal), findsNothing);
    });

    testWidgets('verrouiller à la demande', (tester) async {
      await ouvrir(tester);
      await tester.tap(find.byTooltip('Verrouiller'));
      await attendre(tester);
      expect(find.text('Saisissez votre code'), findsOneWidget);
    });
  });

  group('Code oublié (Q16)', () {
    testWidgets('avec la personne de confiance : nouveau code', (tester) async {
      await definirPin();
      await b.designerMama();
      await demarrer(tester);
      await tester.tap(find.text('Code oublié ?'));
      await attendre(tester);
      expect(find.textContaining('Demandez à Maman'), findsOneWidget);

      await tester.enterText(find.byType(EditableText).first, '000000');
      await tester.tap(find.text('Valider'));
      await attendre(tester);
      expect(find.text(CodeRefus.codeInvalide.libelle), findsOneWidget);

      await tester.enterText(find.byType(EditableText).first, b.codeMama());
      await tester.tap(find.text('Valider'));
      await attendre(tester);
      expect(find.text('Nouveau code'), findsOneWidget);
      await taper(tester, '135790');
      await taper(tester, '135790');
      await attendre(tester);
      expect(find.byType(EcranPrincipal), findsOneWidget);
      expect(await b.acces().verifierPin('135790'), isA<PinAccepte>());
      expect(b.journal.brut.last.type, Ev.pinReinitialise);
    });

    testWidgets('sans personne de confiance : seulement l’effacement', (
      tester,
    ) async {
      await definirPin();
      await demarrer(tester);
      await tester.tap(find.text('Code oublié ?'));
      await attendre(tester);
      expect(
        find.textContaining('Aucune personne de confiance'),
        findsOneWidget,
      );
      expect(find.text('Valider'), findsNothing);
      await tester.tap(find.text('Effacer les données'));
      await attendre(tester);
      await tester.tap(find.text('Effacer'));
      await attendre(tester);
      // Confirmation absente : rien n'est effacé.
      expect(await b.acces().pinDefini(), isTrue);
    });
  });

  group('Erreurs d’ouverture (messages génériques)', () {
    Future<void> ouvrirAvec(WidgetTester tester, Object erreur) async {
      await definirPin();
      b.erreurMoteur = erreur;
      await demarrer(tester);
      await taper(tester, '482913');
      await attendre(tester);
    }

    testWidgets('journal altéré', (tester) async {
      await ouvrirAvec(
        tester,
        const JournalCorrompu(JournalRompu(3, CauseRupture.macInvalide)),
      );
      expect(find.textContaining('Journal altéré'), findsOneWidget);
      expect(find.textContaining('macInvalide'), findsNothing);
    });

    testWidgets('chiffrement absent', (tester) async {
      await ouvrirAvec(tester, const ChiffrementIndisponible());
      expect(
        find.text('Chiffrement indisponible : ouverture refusée.'),
        findsOneWidget,
      );
    });

    testWidgets('autre erreur : aucun détail', (tester) async {
      await ouvrirAvec(tester, Exception('détail interne'));
      expect(find.text('Impossible d’ouvrir la base.'), findsOneWidget);
      expect(find.textContaining('détail interne'), findsNothing);
    });
  });
}
