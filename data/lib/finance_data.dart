/// Couche données : base Drift chiffrée (SQLite3MultipleCiphers, mode SQLCipher).
///
/// Android, iOS : fichier et binaire natif. Navigateur : IndexedDB et
/// `sqlite3mc.wasm`, dans `package:finance_data/web.dart` (ADR 0012).
library;

export 'src/acces/deriveur_argon2id.dart';
export 'src/base/base_finance.dart';
export 'src/base/emplacement_base.dart';
export 'src/chiffrement/cle_base.dart';
export 'src/chiffrement/cle_journal.dart';
export 'src/chiffrement/ouverture_chiffree.dart';
export 'src/horloge/heures.dart';
export 'src/journal/stockage_journal_drift.dart';
export 'src/plateforme/natif.dart'
    if (dart.library.js_interop) 'src/plateforme/vide.dart';
export 'src/sauvegarde/format_sauvegarde.dart';
export 'src/sauvegarde/service_sauvegarde.dart';
