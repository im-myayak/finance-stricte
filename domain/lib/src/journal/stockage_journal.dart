import 'entree_journal.dart';

/// Port de persistance du journal (implémenté par la couche données).
///
/// Ajout seul : aucune méthode de modification ni de suppression.
abstract interface class StockageJournal {
  /// Dernière entrée, ou `null` si le journal est vide.
  Future<EntreeJournal?> derniere();

  /// Entrée de numéro [sequence], ou `null`.
  Future<EntreeJournal?> lire(int sequence);

  /// Entrées de numéro ≥ [sequence], dans l'ordre.
  Stream<EntreeJournal> lireDepuis(int sequence);

  /// Ajoute [entrees] dans une seule transaction : toutes ou aucune.
  /// Refuse un lot dont la première séquence ne suit pas la dernière.
  Future<void> ajouter(List<EntreeJournal> entrees);
}

/// Le lot ne suit pas la dernière entrée (écriture concurrente ou bug).
final class SequenceInattendue implements Exception {
  const SequenceInattendue(this.attendue, this.recue);
  final int attendue;
  final int recue;

  @override
  String toString() => 'SequenceInattendue: attendue $attendue, reçue $recue';
}

/// Implémentation en mémoire (tests et outillage).
final class StockageJournalEnMemoire implements StockageJournal {
  final List<EntreeJournal> _entrees = [];

  /// Accès direct pour simuler une altération dans les tests.
  List<EntreeJournal> get brut => _entrees;

  @override
  Future<EntreeJournal?> derniere() async =>
      _entrees.isEmpty ? null : _entrees.last;

  @override
  Future<EntreeJournal?> lire(int sequence) async =>
      sequence >= 1 && sequence <= _entrees.length
      ? _entrees[sequence - 1]
      : null;

  @override
  Stream<EntreeJournal> lireDepuis(int sequence) =>
      Stream.fromIterable(_entrees.skip(sequence < 1 ? 0 : sequence - 1));

  @override
  Future<void> ajouter(List<EntreeJournal> entrees) async {
    var attendue = _entrees.length + 1;
    for (final e in entrees) {
      if (e.sequence != attendue) {
        throw SequenceInattendue(attendue, e.sequence);
      }
      attendue++;
    }
    _entrees.addAll(entrees);
  }
}
