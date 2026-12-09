import 'package:drift/drift.dart';

part 'base_finance.g.dart';

/// Réglages de l'application (clé / valeur).
///
/// Seule table du lot 0 : elle prouve la chaîne Drift + chiffrement. Les
/// tables métier (comptes, coffres, journal…) arrivent aux lots 1 et 2.
class Parametres extends Table {
  TextColumn get cle => text()();
  TextColumn get valeur => text()();

  @override
  Set<Column<Object>> get primaryKey => {cle};

  @override
  bool get isStrict => true;
}

@DriftDatabase(tables: [Parametres])
class BaseFinance extends _$BaseFinance {
  BaseFinance(super.e);

  @override
  int get schemaVersion => 1;
}
