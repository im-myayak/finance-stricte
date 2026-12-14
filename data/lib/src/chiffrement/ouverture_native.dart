import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:sqlite3/sqlite3.dart';

import '../base/emplacement_base.dart';
import 'cle_base.dart';
import 'ouverture_chiffree.dart';

/// Configure une connexion native (voir [configurerConnexionAvec]).
void configurerConnexion(Database db, CleBase cle) =>
    configurerConnexionAvec(db, cle, sqlite3.openInMemory);

/// Ouvre (ou crée) la base chiffrée dans un isolat d'arrière-plan.
QueryExecutor ouvrirBaseChiffree(File fichier, CleBase cle) {
  final hex = cle.hex; // seul le texte traverse la frontière de l'isolat
  return NativeDatabase.createInBackground(
    fichier,
    setup: (db) => configurerConnexion(db, CleBase.depuisHex(hex)),
  );
}

/// Base dans un fichier ; la temporaire est `<fichier>.restauration`.
final class EmplacementFichier implements EmplacementBase {
  EmplacementFichier(this.fichier);

  final File fichier;

  File get temporaire => File('${fichier.path}.restauration');

  File _f(bool temporaire) => temporaire ? this.temporaire : fichier;

  @override
  String get chemin => fichier.path;

  @override
  QueryExecutor ouvrir(CleBase cle, {bool temporaire = false}) =>
      ouvrirBaseChiffree(_f(temporaire), cle);

  @override
  Future<bool> existe({bool temporaire = false}) => _f(temporaire).exists();

  @override
  Future<void> effacer({bool temporaire = false}) async {
    final f = _f(temporaire);
    for (final suffixe in ['', '-journal', '-wal', '-shm']) {
      final x = File('${f.path}$suffixe');
      if (x.existsSync()) x.deleteSync();
    }
  }

  @override
  Future<void> promouvoirTemporaire() async {
    if (!temporaire.existsSync()) return;
    await effacer();
    temporaire.renameSync(fichier.path);
  }
}
