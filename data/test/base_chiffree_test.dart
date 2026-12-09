import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:finance_data/finance_data.dart';
import 'package:sqlite3/sqlite3.dart' as s3;
import 'package:test/test.dart';

void main() {
  // Chaque test ouvre sa propre base sur un fichier distinct.
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late Directory dossier;
  late File fichier;
  final cle = CleBase(List.generate(32, (i) => i));
  final autreCle = CleBase(List.generate(32, (i) => 255 - i));

  setUp(() {
    dossier = Directory.systemTemp.createTempSync('fs_test_');
    fichier = File('${dossier.path}/finance.db');
  });

  tearDown(() => dossier.deleteSync(recursive: true));

  test('la bibliothèque chargée est SQLite3MultipleCiphers', () {
    expect(versionSqlite3mc(s3.sqlite3.openInMemory()), isNotEmpty);
  });

  test('écrit puis relit avec la bonne clé', () async {
    final base = BaseFinance(ouvrirBaseChiffree(fichier, cle));
    await base
        .into(base.parametres)
        .insert(ParametresCompanion.insert(cle: 'langue', valeur: 'fr'));
    await base.close();

    final relue = BaseFinance(ouvrirBaseChiffree(fichier, cle));
    final lignes = await relue.select(relue.parametres).get();
    expect(lignes.single.valeur, 'fr');
    await relue.close();
  });

  test('le fichier sur disque est chiffré (pas d’en-tête SQLite ni de texte clair)', () async {
    final base = BaseFinance(ouvrirBaseChiffree(fichier, cle));
    await base
        .into(base.parametres)
        .insert(
          ParametresCompanion.insert(
            cle: 'secret',
            valeur: 'MOTIF-EN-CLAIR-123',
          ),
        );
    await base.close();

    final octets = fichier.readAsBytesSync();
    expect(String.fromCharCodes(octets.take(15)), isNot('SQLite format 3'));
    expect(String.fromCharCodes(octets), isNot(contains('MOTIF-EN-CLAIR-123')));
  });

  test('une mauvaise clé est refusée', () async {
    final base = BaseFinance(ouvrirBaseChiffree(fichier, cle));
    await base.select(base.parametres).get();
    await base.close();

    final mauvaise = BaseFinance(ouvrirBaseChiffree(fichier, autreCle));
    await expectLater(
      mauvaise.select(mauvaise.parametres).get(),
      throwsA(anything),
    );
    await mauvaise.close();
  });

  test('le fichier n’est pas lisible sans clé par SQLite', () async {
    final base = BaseFinance(ouvrirBaseChiffree(fichier, cle));
    await base.select(base.parametres).get();
    await base.close();

    final brute = s3.sqlite3.open(fichier.path);
    expect(
      () => brute.select('SELECT count(*) FROM sqlite_master'),
      throwsA(isA<s3.SqliteException>()),
    );
    brute.close();
  });

  test('le schéma utilise le chiffrement SQLCipher v4 (AES-256)', () async {
    final base = BaseFinance(ouvrirBaseChiffree(fichier, cle));
    final r = await base.customSelect('PRAGMA cipher').getSingle();
    expect(r.data.values.single, 'sqlcipher');
    final legacy = await base.customSelect('PRAGMA legacy').getSingle();
    expect('${legacy.data.values.single}', '4');
    await base.close();
  });

  test('version de schéma 2 (journal)', () {
    final base = BaseFinance(ouvrirBaseChiffree(fichier, cle));
    expect(base.schemaVersion, 2);
    return base.close();
  });

  test('une bibliothèque sans chiffrement est détectée', () {
    expect(
      () => verifierChiffrementDisponible(_SansChiffrement()),
      throwsA(isA<ChiffrementIndisponible>()),
    );
    expect(
      const ChiffrementIndisponible().toString(),
      contains('SQLite3MultipleCiphers'),
    );
  });
}

/// Simule le repli silencieux sur le SQLite du système.
class _SansChiffrement implements Requeteur {
  @override
  List<Map<String, Object?>> requete(String sql) => throw s3.SqliteException(
    extendedResultCode: 1,
    message: 'no such function',
  );
}
