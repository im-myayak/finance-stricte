import 'package:drift/drift.dart';

part 'base_finance.g.dart';

/// Réglages de l'application (clé / valeur).
class Parametres extends Table {
  TextColumn get cle => text()();
  TextColumn get valeur => text()();

  @override
  Set<Column<Object>> get primaryKey => {cle};

  @override
  bool get isStrict => true;
}

/// Journal en ajout seul (R5), source de vérité.
///
/// Des déclencheurs SQLite interdisent UPDATE et DELETE : même un bug de la
/// couche données ne peut pas réécrire l'historique. Un attaquant qui écrit
/// directement dans le fichier est, lui, détecté par le MAC chaîné.
@DataClassName('LigneJournal')
class Journal extends Table {
  IntColumn get sequence => integer()();

  /// Microsecondes depuis l'époque Unix, UTC.
  IntColumn get horodatageUs => integer()();
  TextColumn get type => text()();

  /// Données en JSON canonique.
  TextColumn get donnees => text()();
  BlobColumn get macPrecedent => blob()();
  BlobColumn get mac => blob()();

  @override
  Set<Column<Object>> get primaryKey => {sequence};

  @override
  bool get isStrict => true;
}

/// Déclencheurs qui rendent la table `journal` immuable.
const List<String> declencheursJournal = [
  '''CREATE TRIGGER IF NOT EXISTS journal_sans_modification
     BEFORE UPDATE ON journal
     BEGIN SELECT RAISE(ABORT, 'journal en ajout seul'); END''',
  '''CREATE TRIGGER IF NOT EXISTS journal_sans_suppression
     BEFORE DELETE ON journal
     BEGIN SELECT RAISE(ABORT, 'journal en ajout seul'); END''',
];

@DriftDatabase(tables: [Parametres, Journal])
class BaseFinance extends _$BaseFinance {
  BaseFinance(super.e);

  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
      for (final d in declencheursJournal) {
        await customStatement(d);
      }
    },
    onUpgrade: (m, de, vers) async {
      if (de < 2) {
        await m.createTable(journal);
        for (final d in declencheursJournal) {
          await customStatement(d);
        }
      }
    },
  );
}
