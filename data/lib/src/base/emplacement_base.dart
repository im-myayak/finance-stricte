import 'package:drift/drift.dart';

import '../chiffrement/cle_base.dart';

/// Où vit la base chiffrée : un fichier (Android, iOS) ou IndexedDB
/// (navigateur, ADR 0012).
///
/// Deux emplacements : la base principale et une base temporaire, écrite à
/// côté pendant une restauration puis promue (ADR 0010).
abstract interface class EmplacementBase {
  /// Chemin du fichier principal ; `null` hors système de fichiers.
  String? get chemin;

  /// Ouvre (ou crée) la base, chiffrée par [cle].
  QueryExecutor ouvrir(CleBase cle, {bool temporaire = false});

  Future<bool> existe({bool temporaire = false});

  /// Efface la base et ses fichiers annexes. La base doit être fermée.
  Future<void> effacer({bool temporaire = false});

  /// Remplace la base principale par la temporaire. Les deux doivent être
  /// fermées. Interrompue, l'opération se reprend en la rappelant tant que
  /// la temporaire existe.
  Future<void> promouvoirTemporaire();
}
