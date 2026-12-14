import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:finance_data/finance_data.dart';
import 'package:finance_domain/finance_domain.dart';
import 'package:test/test.dart';

import 'cle_base_test.dart' show CoffreMemoire;

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  const mdp = 'cheval agrafe pile 42';
  final cleBase = CleBase(List.generate(32, (i) => i));
  final cleJournal = List.generate(32, (i) => 100 + i);
  final t0 = DateTime.utc(2026, 12, 9, 10);
  final service = ServiceSauvegarde(
    kdf: ParametresArgon2id.pin,
    aleatoire: Random(9),
  );

  late Directory dossier;
  late File fichier;
  late CoffreMemoire coffre;

  setUp(() {
    dossier = Directory.systemTemp.createTempSync('fs_sauvegarde_');
    fichier = File('${dossier.path}/finance.db');
    coffre = CoffreMemoire();
  });
  tearDown(() => dossier.deleteSync(recursive: true));

  /// Téléphone A : un journal de [n] entrées.
  Future<StockageJournalEnMemoire> journalDe(int n, {List<int>? cle}) async {
    final s = StockageJournalEnMemoire();
    final r = RegistreJournal(s, SignataireHmacSha256(cle ?? cleJournal));
    await r.ouvrir();
    for (var i = 0; i < n; i++) {
      await r.inscrire([
        OperationAInscrire(Ev.depense, {'id': 'd$i', 'montant': 1000 * i}),
      ], t0.add(Duration(minutes: i)));
    }
    return s;
  }

  Future<Uint8List> exporter(StockageJournal j) => service.exporter(
    journal: j,
    cleJournal: cleJournal,
    motDePasse: mdp,
    maintenant: t0.add(const Duration(days: 1)),
  );

  /// Rechiffre un contenu modifié avec le bon mot de passe (attaque par
  /// quelqu'un qui connaît le mot de passe mais pas la clé du journal).
  Future<Uint8List> forger(
    Uint8List f,
    void Function(Map<String, Object?>) modifier,
  ) async {
    final clair = await EnveloppeSauvegarde.dechiffrer(f, mdp);
    final c = jsonDecode(utf8.decode(clair)) as Map<String, Object?>;
    modifier(c);
    return EnveloppeSauvegarde.chiffrer(
      utf8.encode(jsonEncode(c)),
      mdp,
      p: ParametresArgon2id.pin,
    );
  }

  group('Export', () {
    test('journal complet, clé HMAC et point de contrôle', () async {
      final f = await exporter(await journalDe(3));
      final s = await service.lire(f, mdp);
      expect(s.nombreOperations, 3);
      expect(s.creeLe, t0.add(const Duration(days: 1)));
      expect(s.derniereOperation, t0.add(const Duration(minutes: 2)));
      expect(s.pointDeControle!.sequence, 3);
      expect(s.toString(), isNot(contains('montant')));
    });

    test('refuse d’exporter un journal rompu', () async {
      final j = await journalDe(3);
      final e = j.brut[1];
      j.brut[1] = EntreeJournal(
        sequence: e.sequence,
        horodatage: e.horodatage,
        type: e.type,
        donnees: {...e.donnees, 'montant': 1},
        macPrecedent: e.macPrecedent,
        mac: e.mac,
      );
      await expectLater(exporter(j), throwsA(isA<JournalCorrompu>()));
    });

    test('mot de passe trop court refusé', () async {
      await expectLater(
        service.exporter(
          journal: await journalDe(1),
          cleJournal: cleJournal,
          motDePasse: 'court',
          maintenant: t0,
        ),
        throwsA(isA<MotDePasseTropFaible>()),
      );
    });

    test('journal vide : exportable et restaurable', () async {
      final s = await service.lire(
        await exporter(StockageJournalEnMemoire()),
        mdp,
      );
      expect(s.nombreOperations, 0);
      expect(s.derniereOperation, isNull);
      coffre.valeurs[MoteurRegles.clePointDeControle] = 'ancien';
      await service.restaurer(
        s,
        emplacement: EmplacementFichier(fichier),
        cleBase: cleBase,
        coffre: coffre,
      );
      expect(coffre.valeurs[MoteurRegles.clePointDeControle], isNull);
    });
  });

  group('Lecture : journal revérifié en entier', () {
    test('entrée modifiée avec le bon mot de passe : refusée', () async {
      final f = await forger(await exporter(await journalDe(3)), (c) {
        final l = ((c['entrees']! as List)[0] as List);
        (l[3]! as Map)['montant'] = 999999999;
      });
      await expectLater(
        service.lire(f, mdp),
        throwsA(
          isA<SauvegardeCorrompue>().having(
            (e) => e.rupture?.cause,
            'cause',
            CauseRupture.macInvalide,
          ),
        ),
      );
    });

    test(
      'dernières entrées retirées : point de contrôle non atteint',
      () async {
        final f = await forger(await exporter(await journalDe(3)), (c) {
          (c['entrees']! as List).removeLast();
        });
        await expectLater(
          service.lire(f, mdp),
          throwsA(isA<SauvegardeCorrompue>()),
        );
      },
    );

    test('entrées ajoutées après le point de contrôle : refusées', () async {
      final long = await journalDe(4);
      final f = await forger(await exporter(await journalDe(3)), (c) {
        final e = long.brut[3];
        (c['entrees']! as List).add([
          e.sequence,
          e.horodatage.microsecondsSinceEpoch,
          e.type,
          e.donnees,
          hex(e.macPrecedent),
          hex(e.mac),
        ]);
      });
      await expectLater(
        service.lire(f, mdp),
        throwsA(isA<SauvegardeCorrompue>()),
      );
    });

    test('contenu mal formé ou de format inconnu : refusé', () async {
      final f = await exporter(await journalDe(1));
      for (final (modif, type) in [
        ((Map<String, Object?> c) => c['format'] = 2, SauvegardeIllisible),
        (
          (Map<String, Object?> c) => c['cle_journal'] = 'x',
          SauvegardeCorrompue,
        ),
        (
          (Map<String, Object?> c) => c['point_de_controle'] = 'x',
          SauvegardeCorrompue,
        ),
        ((Map<String, Object?> c) => c['entrees'] = 'x', SauvegardeCorrompue),
        (
          (Map<String, Object?> c) =>
              ((c['entrees']! as List)[0] as List)[4] = 'z',
          SauvegardeCorrompue,
        ),
        (
          (Map<String, Object?> c) =>
              ((c['entrees']! as List)[0] as List)[0] = 7,
          SauvegardeCorrompue,
        ),
      ]) {
        await expectLater(
          service.lire(await forger(f, modif), mdp),
          throwsA(predicate((e) => e.runtimeType == type)),
        );
      }
      expect(const SauvegardeCorrompue(null).toString(), contains('contenu'));
    });
  });

  group('Restauration (US-10, Q17)', () {
    test('sur un autre téléphone : journal identique et vérifiable', () async {
      final a = await journalDe(5);
      final s = await service.lire(await exporter(a), mdp);
      // Téléphone B : coffre vide, autre clé de base.
      await service.restaurer(
        s,
        emplacement: EmplacementFichier(fichier),
        cleBase: cleBase,
        coffre: coffre,
      );
      expect(await GestionnaireCleJournal(coffre).obtenirOuCreer(), cleJournal);
      final base = BaseFinance(ouvrirBaseChiffree(fichier, cleBase));
      final pdc = PointDeControle.deserialiser(
        coffre.valeurs[MoteurRegles.clePointDeControle]!,
      );
      final r = RegistreJournal(
        StockageJournalDrift(base),
        await GestionnaireCleJournal(coffre).signataire(),
      );
      await r.ouvrir(depuis: pdc, complet: true);
      expect(r.derniereSequence, 5);
      expect(
        (await r.lireTout().toList()).map((e) => e.mac),
        a.brut.map((e) => e.mac),
      );
      await base.close();
      expect(
        coffre.valeurs.keys,
        isNot(contains(ServiceSauvegarde.cleEnAttente)),
      );
      expect(File('${fichier.path}.restauration').existsSync(), isFalse);
    });

    test(
      'Q17 : quota d’urgence, codes consommés et horloge conservés',
      () async {
        coffre.valeurs
          ..[MoteurRegles.cleTrimestreUrgence] = '2026-T4'
          ..[MoteurRegles.cleDernierPas('mama')] = '999'
          ..[HorlogeDeConfiance.cleMaxVue] = '123';
        final s = await service.lire(await exporter(await journalDe(2)), mdp);
        await service.restaurer(
          s,
          emplacement: EmplacementFichier(fichier),
          cleBase: cleBase,
          coffre: coffre,
        );
        expect(coffre.valeurs[MoteurRegles.cleTrimestreUrgence], '2026-T4');
        expect(coffre.valeurs[MoteurRegles.cleDernierPas('mama')], '999');
        expect(coffre.valeurs[HorlogeDeConfiance.cleMaxVue], '123');
      },
    );

    test('remplace une base existante plus récente', () async {
      final base = BaseFinance(ouvrirBaseChiffree(fichier, cleBase));
      final r = RegistreJournal(
        StockageJournalDrift(base),
        SignataireHmacSha256(List.filled(32, 1)),
      );
      await r.ouvrir();
      await r.inscrire([const OperationAInscrire('x', {})], t0);
      await r.inscrire([const OperationAInscrire('x', {})], t0);
      await base.close();

      final s = await service.lire(await exporter(await journalDe(1)), mdp);
      await service.restaurer(
        s,
        emplacement: EmplacementFichier(fichier),
        cleBase: cleBase,
        coffre: coffre,
      );
      final relue = BaseFinance(ouvrirBaseChiffree(fichier, cleBase));
      expect(await relue.select(relue.journal).get(), hasLength(1));
      await relue.close();
    });

    test(
      'app tuée après la copie : la restauration se termine au démarrage',
      () async {
        final s = await service.lire(await exporter(await journalDe(2)), mdp);
        // Simule : nouvelle base écrite à côté, clés posées en attente,
        // échange des fichiers non fait.
        final tmp = File('${fichier.path}.restauration');
        await service.restaurer(
          s,
          emplacement: EmplacementFichier(tmp),
          cleBase: cleBase,
          coffre: CoffreMemoire(),
        );
        fichier.writeAsStringSync('ancienne base');
        coffre.valeurs
          ..[ServiceSauvegarde.cleEnAttente] = hex(cleJournal)
          ..[ServiceSauvegarde.pdcEnAttente] = s.pointDeControle!.serialiser();

        await ServiceSauvegarde.finaliserRestauration(
          emplacement: EmplacementFichier(fichier),
          coffre: coffre,
        );
        expect(tmp.existsSync(), isFalse);
        final base = BaseFinance(ouvrirBaseChiffree(fichier, cleBase));
        expect(await base.select(base.journal).get(), hasLength(2));
        await base.close();
        expect(
          coffre.valeurs[GestionnaireCleJournal.nomEntree],
          hex(cleJournal),
        );
        expect(
          coffre.valeurs.keys,
          isNot(contains(ServiceSauvegarde.pdcEnAttente)),
        );
      },
    );

    test('app tuée avant la pose des clés : copie abandonnée', () async {
      final tmp = File('${fichier.path}.restauration')..writeAsStringSync('x');
      fichier.writeAsStringSync('base actuelle');
      await ServiceSauvegarde.finaliserRestauration(
        emplacement: EmplacementFichier(fichier),
        coffre: coffre,
      );
      expect(tmp.existsSync(), isFalse);
      expect(fichier.readAsStringSync(), 'base actuelle');
    });

    test('clé en attente illisible : erreur franche', () async {
      coffre.valeurs
        ..[ServiceSauvegarde.cleEnAttente] = 'x'
        ..[ServiceSauvegarde.pdcEnAttente] = '';
      await expectLater(
        ServiceSauvegarde.finaliserRestauration(
          emplacement: EmplacementFichier(fichier),
          coffre: coffre,
        ),
        throwsA(isA<CleJournalCorrompue>()),
      );
    });
  });
}
