import 'package:sqlite3/common.dart';

import 'cle_base.dart';

/// Exécute une requête et renvoie les lignes. Sert à tester la vérification
/// du chiffrement sans dépendre du binaire SQLite chargé.
abstract interface class Requeteur {
  List<Map<String, Object?>> requete(String sql);
}

final class _RequeteurSqlite implements Requeteur {
  _RequeteurSqlite(this._db);
  final CommonDatabase _db;

  @override
  List<Map<String, Object?>> requete(String sql) => [
    for (final r in _db.select(sql)) Map.of(r),
  ];
}

/// La bibliothèque SQLite chargée ne sait pas chiffrer.
///
/// Dart peut retomber silencieusement sur le SQLite du système si les
/// ressources natives ne se chargent pas (ou le navigateur charger un
/// `sqlite3.wasm` sans chiffrement) : on refuse alors d'ouvrir la base
/// plutôt que d'écrire en clair.
final class ChiffrementIndisponible implements Exception {
  const ChiffrementIndisponible();

  @override
  String toString() =>
      'ChiffrementIndisponible: SQLite3MultipleCiphers non chargé';
}

/// Version de SQLite3MultipleCiphers, ou lève [ChiffrementIndisponible].
String versionSqlite3mc(CommonDatabase db) =>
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

/// Schéma de chiffrement de SQLite3MultipleCiphers.
enum Chiffre {
  /// Téléphone (Q20, ADR 0003) : SQLCipher v4, AES-256-CBC + HMAC-SHA512.
  sqlcipher,

  /// Navigateur (ADR 0012) : ChaCha20-Poly1305, seul schéma compilé dans
  /// `sqlite3mc.wasm`. Chiffrement authentifié, 256 bits.
  chacha20,
}

/// Configure une connexion : clé brute 256 bits, schéma [chiffre].
///
/// [memoire] ouvre une base en mémoire avec la même bibliothèque : on y
/// vérifie la présence de SQLite3MultipleCiphers, car sur un fichier déjà
/// chiffré toute requête avant la clé échoue (« file is not a database »).
///
/// Les pragmas `cipher` et `legacy` doivent précéder `key`.
void configurerConnexionAvec(
  CommonDatabase db,
  CleBase cle,
  CommonDatabase Function() memoire, {
  Chiffre chiffre = Chiffre.sqlcipher,
}) {
  final m = memoire();
  try {
    versionSqlite3mc(m);
  } finally {
    m.close();
  }
  switch (chiffre) {
    case Chiffre.sqlcipher:
      db
        ..execute("PRAGMA cipher = 'sqlcipher'")
        ..execute('PRAGMA legacy = 4');
    case Chiffre.chacha20:
      db.execute("PRAGMA cipher = 'chacha20'");
  }
  db
    // Clé brute (x'…') : pas de dérivation PBKDF2, la clé est déjà aléatoire.
    ..execute("PRAGMA key = \"x'${cle.hex}'\"")
    // Force la lecture d'une page : échoue tout de suite si la clé est fausse.
    ..select('SELECT count(*) FROM sqlite_master')
    ..execute('PRAGMA foreign_keys = ON')
    ..execute('PRAGMA secure_delete = ON');
}
