import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:sqlite3/sqlite3.dart';

import 'cle_base.dart';

/// Exécute une requête et renvoie les lignes. Sert à tester la vérification
/// du chiffrement sans dépendre du binaire SQLite chargé.
abstract interface class Requeteur {
  List<Map<String, Object?>> requete(String sql);
}

final class _RequeteurSqlite implements Requeteur {
  _RequeteurSqlite(this._db);
  final Database _db;

  @override
  List<Map<String, Object?>> requete(String sql) => [
    for (final r in _db.select(sql)) Map.of(r),
  ];
}

/// La bibliothèque SQLite chargée ne sait pas chiffrer.
///
/// Dart peut retomber silencieusement sur le SQLite du système si les
/// ressources natives ne se chargent pas : on refuse alors d'ouvrir la base
/// plutôt que d'écrire en clair.
final class ChiffrementIndisponible implements Exception {
  const ChiffrementIndisponible();

  @override
  String toString() =>
      'ChiffrementIndisponible: SQLite3MultipleCiphers non chargé';
}

/// Version de SQLite3MultipleCiphers, ou lève [ChiffrementIndisponible].
String versionSqlite3mc(Database db) =>
    verifierChiffrementDisponible(_RequeteurSqlite(db));

String verifierChiffrementDisponible(Requeteur db) {
  try {
    final v = db.requete('SELECT sqlite3mc_version() AS v').single['v'];
    if (v is String && v.isNotEmpty) return v;
  } on SqliteException {
    // fonction absente : pas SQLite3MultipleCiphers
  }
  throw const ChiffrementIndisponible();
}

/// Configure une connexion : chiffrement SQLCipher v4, clé brute 256 bits.
///
/// Les pragmas `cipher` et `legacy` doivent précéder `key`.
void configurerConnexion(Database db, CleBase cle) {
  // Vérifié sur une base mémoire : sur un fichier déjà chiffré, toute requête
  // avant la clé échoue (« file is not a database »).
  final memoire = sqlite3.openInMemory();
  try {
    versionSqlite3mc(memoire);
  } finally {
    memoire.close();
  }
  db
    ..execute("PRAGMA cipher = 'sqlcipher'")
    ..execute('PRAGMA legacy = 4')
    // Clé brute (x'…') : pas de dérivation PBKDF2, la clé est déjà aléatoire.
    ..execute("PRAGMA key = \"x'${cle.hex}'\"")
    // Force la lecture d'une page : échoue tout de suite si la clé est fausse.
    ..select('SELECT count(*) FROM sqlite_master')
    ..execute('PRAGMA foreign_keys = ON')
    ..execute('PRAGMA secure_delete = ON');
}

/// Ouvre (ou crée) la base chiffrée dans un isolat d'arrière-plan.
QueryExecutor ouvrirBaseChiffree(File fichier, CleBase cle) {
  final hex = cle.hex; // seul le texte traverse la frontière de l'isolat
  return NativeDatabase.createInBackground(
    fichier,
    setup: (db) => configurerConnexion(db, CleBase.depuisHex(hex)),
  );
}
