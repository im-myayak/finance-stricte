import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:finance_data/finance_data.dart';
import 'package:finance_domain/finance_domain.dart';
import 'package:test/test.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late Directory dossier;
  late File fichier;
  final cle = CleBase(List.generate(32, (i) => i));
  final signataire = SignataireHmacSha256(List.generate(32, (i) => 100 + i));
  final t0 = DateTime.utc(2026, 12, 9, 10);

  setUp(() {
    dossier = Directory.systemTemp.createTempSync('fs_journal_');
    fichier = File('${dossier.path}/finance.db');
  });

  tearDown(() => dossier.deleteSync(recursive: true));

  Future<(BaseFinance, RegistreJournal)> ouvrir() async {
    final base = BaseFinance(ouvrirBaseChiffree(fichier, cle));
    final r = RegistreJournal(StockageJournalDrift(base), signataire);
    await r.ouvrir();
    return (base, r);
  }

  test('inscrit, relit après réouverture et vérifie la chaîne', () async {
    final (base, r) = await ouvrir();
    await r.inscrire([
      const OperationAInscrire('revenu_saisi', {
        'montant': 5000000,
        'repartition': [
          {'cible': 'coffre', 'montant': 1000000},
        ],
        'note': 'salaire décembre',
      }),
      const OperationAInscrire('depense_saisie', {'montant': 12500}),
    ], t0);
    await base.close();

    final (base2, r2) = await ouvrir();
    expect(r2.derniereSequence, 2);
    expect(await r2.verifier(), isA<JournalIntegre>());
    final premiere = (await r2.lireTout().first);
    expect(premiere.donnees['montant'], 5000000);
    expect(premiere.horodatage, t0);
    await base2.close();
  });

  test('lecture paginée', () async {
    final (base, r) = await ouvrir();
    for (var i = 0; i < 7; i++) {
      await r.inscrire([
        OperationAInscrire('x', {'i': i}),
      ], t0);
    }
    final s = StockageJournalDrift(base);
    final lues = await s.lireDepuis(2, taillePage: 3).toList();
    expect(lues.map((e) => e.sequence), [2, 3, 4, 5, 6, 7]);
    expect(await s.lire(99), isNull);
    expect((await s.derniere())!.sequence, 7);
    await base.close();
  });

  test('UPDATE et DELETE refusés par la base (ajout seul)', () async {
    final (base, r) = await ouvrir();
    await r.inscrire([
      const OperationAInscrire('x', {'m': 1}),
    ], t0);
    await expectLater(
      base.customStatement("UPDATE journal SET donnees = '{}'"),
      throwsA(anything),
    );
    await expectLater(
      base.customStatement('DELETE FROM journal'),
      throwsA(anything),
    );
    expect(await r.verifier(), isA<JournalIntegre>());
    await base.close();
  });

  test(
    'altération directe (déclencheurs supprimés) détectée par le MAC',
    () async {
      final (base, r) = await ouvrir();
      await r.inscrire([
        const OperationAInscrire('x', {'m': 1000}),
      ], t0);
      await r.inscrire([
        const OperationAInscrire('x', {'m': 2000}),
      ], t0);
      await base.customStatement('DROP TRIGGER journal_sans_modification');
      await base.customStatement(
        "UPDATE journal SET donnees = '{\"m\":1}' WHERE sequence = 1",
      );
      final res = await r.verifier();
      expect(res, isA<JournalRompu>());
      expect((res as JournalRompu).cause, CauseRupture.macInvalide);
      await base.close();
    },
  );

  test('séquence inattendue refusée, rien écrit', () async {
    final (base, r) = await ouvrir();
    await r.inscrire([const OperationAInscrire('x', {})], t0);
    final e = (await r.lireTout().first);
    await expectLater(
      StockageJournalDrift(base).ajouter([e]),
      throwsA(isA<SequenceInattendue>()),
    );
    expect(await r.lireTout().length, 1);
    await base.close();
  });

  test(
    'migration v1 → v2 : la table journal et ses déclencheurs sont créés',
    () async {
      var base = BaseFinance(ouvrirBaseChiffree(fichier, cle));
      await base.customStatement('SELECT 1');
      await base.customStatement('DROP TRIGGER journal_sans_modification');
      await base.customStatement('DROP TRIGGER journal_sans_suppression');
      await base.customStatement('DROP TABLE journal');
      await base.customStatement('PRAGMA user_version = 1');
      await base.close();

      base = BaseFinance(ouvrirBaseChiffree(fichier, cle));
      final r = RegistreJournal(StockageJournalDrift(base), signataire);
      await r.ouvrir();
      await r.inscrire([const OperationAInscrire('x', {})], t0);
      await expectLater(
        base.customStatement('DELETE FROM journal'),
        throwsA(anything),
      );
      await base.close();
    },
  );
}
