import 'package:drift/drift.dart';
import 'package:drift/wasm.dart';
import 'package:sqlite3/wasm.dart';

import '../base/emplacement_base.dart';
import 'cle_base.dart';
import 'ouverture_chiffree.dart';

/// Base du navigateur (ADR 0012) : SQLite3MultipleCiphers compilé en
/// WebAssembly (`sqlite3mc.wasm`), pages chiffrées par ChaCha20-Poly1305 (le
/// seul schéma de ce binaire ; SQLCipher sur téléphone) stockées dans
/// IndexedDB.
///
/// Ouverte dans le contexte de la page, sans worker : la clé n'a pas à
/// traverser de frontière, et pas besoin des en-têtes COOP/COEP que GitHub
/// Pages ne sait pas poser. Chaque instruction est écrite dans IndexedDB
/// avant de rendre la main ([_Persister]).
///
/// Deux bases IndexedDB, `finance-a` et `finance-b` : la principale est
/// désignée dans le coffre ([cleActive]), l'autre sert de temporaire.
/// IndexedDB ne sait pas renommer : promouvoir, c'est effacer la principale
/// puis changer de désignation.
final class EmplacementNavigateur implements EmplacementBase {
  EmplacementNavigateur(this._coffre, {Uri? wasm})
    : wasm = wasm ?? Uri.parse('sqlite3mc.wasm');

  static const String cleActive = 'base.emplacement';
  static const String _chemin = '/finance.db';

  final CoffreCles _coffre;
  final Uri wasm;

  @override
  String? get chemin => null;

  Future<String> _nom(bool temporaire) async {
    final active = await _coffre.lire(cleActive) ?? 'a';
    final lettre = (active == 'a') != temporaire ? 'a' : 'b';
    return 'finance-$lettre';
  }

  @override
  QueryExecutor ouvrir(CleBase cle, {bool temporaire = false}) {
    IndexedDbFileSystem? fs;
    final hex = cle.hex;
    return LazyDatabase(() async {
      final nom = await _nom(temporaire);
      // Un module par base : chaque module a ses propres systèmes de
      // fichiers, et la clé ne se partage pas.
      final sqlite = await WasmSqlite3.loadFromUrl(wasm);
      sqlite.registerVirtualFileSystem(InMemoryFileSystem(), makeDefault: true);
      final f = fs = await IndexedDbFileSystem.open(dbName: nom, vfsName: nom);
      sqlite.registerVirtualFileSystem(f);
      // Le chiffrement n'agit qu'à travers la couche « multipleciphers- »
      // posée sur le système de fichiers ; sinon PRAGMA key est refusé.
      final db = sqlite.open(_chemin, vfs: 'multipleciphers-$nom');
      return WasmDatabase.opened(
        db,
        setup: (db) => configurerConnexionAvec(
          db,
          CleBase.depuisHex(hex),
          sqlite.openInMemory,
          chiffre: Chiffre.chacha20,
        ),
      );
    }).interceptWith(_Persister(() => fs));
  }

  @override
  Future<bool> existe({bool temporaire = false}) async {
    final nom = await _nom(temporaire);
    final noms = await IndexedDbFileSystem.databases();
    if (noms != null && !noms.contains(nom)) return false;
    final fs = await IndexedDbFileSystem.open(dbName: nom, vfsName: nom);
    try {
      return fs.xAccess(_chemin, 0) != 0;
    } finally {
      await fs.close();
    }
  }

  @override
  Future<void> effacer({bool temporaire = false}) async =>
      IndexedDbFileSystem.deleteDatabase(await _nom(temporaire));

  @override
  Future<void> promouvoirTemporaire() async {
    if (!await existe(temporaire: true)) return;
    // Interrompu ici : la principale est vide, la temporaire intacte ; le
    // prochain appel reprend.
    await effacer();
    final active = await _coffre.lire(cleActive) ?? 'a';
    await _coffre.ecrire(cleActive, active == 'a' ? 'b' : 'a');
  }
}

/// Écrit dans IndexedDB après chaque instruction et à la fermeture.
///
/// `WasmDatabase.opened` ne connaît pas le système de fichiers : sans ce
/// relais, les écritures partiraient en arrière-plan, sans garantie qu'elles
/// soient faites si l'onglet se ferme juste après une opération acceptée.
final class _Persister extends QueryInterceptor {
  _Persister(this._fs);

  /// `null` tant que la base n'est pas ouverte.
  final IndexedDbFileSystem? Function() _fs;

  Future<T> _puisEcrire<T>(Future<T> operation) async {
    final r = await operation;
    await _fs()?.flush();
    return r;
  }

  @override
  Future<void> runBatched(QueryExecutor e, BatchedStatements s) =>
      _puisEcrire(super.runBatched(e, s));

  @override
  Future<void> runCustom(QueryExecutor e, String sql, List<Object?> a) =>
      _puisEcrire(super.runCustom(e, sql, a));

  @override
  Future<int> runInsert(QueryExecutor e, String sql, List<Object?> a) =>
      _puisEcrire(super.runInsert(e, sql, a));

  @override
  Future<int> runUpdate(QueryExecutor e, String sql, List<Object?> a) =>
      _puisEcrire(super.runUpdate(e, sql, a));

  @override
  Future<int> runDelete(QueryExecutor e, String sql, List<Object?> a) =>
      _puisEcrire(super.runDelete(e, sql, a));

  @override
  Future<void> commitTransaction(TransactionExecutor e) =>
      _puisEcrire(super.commitTransaction(e));

  @override
  Future<void> close(QueryExecutor inner) async {
    await inner.close();
    final fs = _fs();
    if (fs == null || fs.isClosed) return;
    await fs.flush();
    // Libère IndexedDB : sinon son effacement resterait bloqué.
    await fs.close();
  }
}
