import 'dart:convert';
import 'dart:ui';

import 'package:finance_domain/finance_domain.dart';
import 'package:finance_stricte/src/ecrans/ecran_plantages.dart';
import 'package:finance_stricte/src/fournisseurs.dart';
import 'package:finance_stricte/src/plantages.dart';
import 'package:finance_stricte/src/plateforme/securite_plateforme.dart';
import 'package:finance_stricte/src/quotidien/dialogue_deblocage.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'aides.dart';

/// Lot 6 : Q21 (root / jailbreak) et Q22 (plantages locaux sans montants).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Q21 : sonde native', () {
    const canal = SecuritePlateformeNative.canal;
    Object? reponse;
    setUp(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(canal, (appel) async {
            expect(appel.method, 'indicesIntegrite');
            if (reponse is Exception) throw reponse!;
            return reponse;
          });
    });
    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(canal, null);
      debugDefaultTargetPlatformOverride = null;
    });

    for (final plateforme in [TargetPlatform.android, TargetPlatform.iOS]) {
      test('${plateforme.name} : indices traduits', () async {
        debugDefaultTargetPlatformOverride = plateforme;
        reponse = ['binaireSu', 'jailbreak'];
        expect(await const SondeIntegriteNative().indices(), {
          IndiceCompromission.binaireSu,
          IndiceCompromission.jailbreak,
        });
        reponse = <String>[];
        expect(await const SondeIntegriteNative().indices(), isEmpty);
      });
    }

    test('indice inconnu ou réponse absente = erreur de sonde', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      reponse = ['nouveau'];
      expect(await const SondeIntegriteNative().indices(), {
        IndiceCompromission.erreurSonde,
      });
      reponse = null;
      expect(await const SondeIntegriteNative().indices(), {
        IndiceCompromission.erreurSonde,
      });
    });

    test('canal en échec : l’erreur remonte au moteur (refus)', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      reponse = PlatformException(code: 'x');
      expect(
        const SondeIntegriteNative().indices(),
        throwsA(isA<PlatformException>()),
      );
    });

    test('bureau : rien à sonder', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      expect(await const SondeIntegriteNative().indices(), isEmpty);
    });

    test('politique par défaut : bloquer l’urgence', () {
      final c = ProviderContainer();
      addTearDown(c.dispose);
      expect(
        c.read(politiqueAppareilProvider),
        PolitiqueAppareilCompromis.bloquerUrgence,
      );
      expect(c.read(sondeIntegriteProvider), isA<SondeIntegriteNative>());
    });
  });

  testWidgets('Q21 : le dialogue de déblocage avertit', (t) async {
    await t.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => demanderDeblocage(
              context,
              besoins: const [RemplacementSansAncienne()],
              urgencePossible: false,
              appareilCompromis: true,
              personne: 'Mama',
              etat: EtatFinances(),
            ),
            child: const Text('ouvrir'),
          ),
        ),
      ),
    );
    await t.tap(find.text('ouvrir'));
    await t.pumpAndSettle();
    expect(find.text(avertissementAppareilCompromis), findsOneWidget);
    expect(find.text('Urgence'), findsNothing);
    expect(find.text('Code de Mama'), findsOneWidget);
  });

  group('Q22 : capture des plantages', () {
    late FlutterExceptionHandler? avant;
    late ErrorCallback? avantPlateforme;
    setUp(() {
      avant = FlutterError.onError;
      avantPlateforme = PlatformDispatcher.instance.onError;
    });
    tearDown(() {
      FlutterError.onError = avant;
      PlatformDispatcher.instance.onError = avantPlateforme;
    });

    test('erreurs Flutter et plateforme consignées, sans montant', () async {
      final fichier = FichierTexteEnMemoire();
      final journal = JournalPlantages(fichier);
      installerCapturePlantages(
        journal,
        maintenant: () => DateTime.utc(2026, 12, 21),
        afficherEnDebug: false,
      );
      FlutterError.onError!(
        FlutterErrorDetails(
          exception: StateError('Solde 5 000 000 GNF du compte "Banque"'),
          stack: StackTrace.current,
        ),
      );
      final traite = PlatformDispatcher.instance.onError!(
        ArgumentError('750000'),
        StackTrace.current,
      );
      expect(traite, isTrue, reason: 'pas de sortie console du moteur');
      final rapports = await journal.lire();
      expect(rapports.map((r) => r.origine), ['flutter', 'plateforme']);
      expect(fichier.contenu, isNot(contains('5 000 000')));
      expect(fichier.contenu, isNot(contains('750000')));
      expect(fichier.contenu, isNot(contains('Banque')));
    });
  });

  testWidgets('Q22 : écran exporter puis vider', (t) async {
    final fichiers = FichiersFaux();
    final journal = JournalPlantages(FichierTexteEnMemoire());
    await journal.consigner(
      RapportPlantage.depuis(
        StateError('Disponible 1 200 000 GNF'),
        null,
        instant: DateTime.utc(2026, 12, 21),
        origine: 'flutter',
      ),
    );
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          journalPlantagesProvider.overrideWithValue(journal),
          selecteurFichiersProvider.overrideWithValue(fichiers),
        ],
        child: const MaterialApp(home: EcranPlantages()),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('1 plantage enregistré.'), findsOneWidget);
    expect(find.textContaining('1 200 000'), findsNothing);

    await t.tap(find.text('Exporter'));
    await t.pumpAndSettle();
    final texte = utf8.decode(fichiers.enregistres.values.single);
    expect(texte, contains('StateError'));
    expect(texte, isNot(contains('200')));
    expect(find.text('Journal enregistré.'), findsOneWidget);

    await t.tap(find.text('Vider le journal'));
    await t.pumpAndSettle();
    expect(find.text('Aucun plantage enregistré.'), findsOneWidget);
  });
}
