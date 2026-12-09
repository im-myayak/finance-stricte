import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:finance_domain/finance_domain.dart';

import '../base/base_finance.dart';

/// Implémentation Drift du port [StockageJournal].
final class StockageJournalDrift implements StockageJournal {
  StockageJournalDrift(this._base);

  final BaseFinance _base;

  @override
  Future<EntreeJournal?> derniere() async {
    final q = _base.select(_base.journal)
      ..orderBy([(t) => OrderingTerm.desc(t.sequence)])
      ..limit(1);
    final l = await q.getSingleOrNull();
    return l == null ? null : _versEntree(l);
  }

  @override
  Future<EntreeJournal?> lire(int sequence) async {
    final q = _base.select(_base.journal)
      ..where((t) => t.sequence.equals(sequence));
    final l = await q.getSingleOrNull();
    return l == null ? null : _versEntree(l);
  }

  @override
  Stream<EntreeJournal> lireDepuis(
    int sequence, {
    int taillePage = 500,
  }) async* {
    var depuis = sequence;
    while (true) {
      final q = _base.select(_base.journal)
        ..where((t) => t.sequence.isBiggerOrEqualValue(depuis))
        ..orderBy([(t) => OrderingTerm.asc(t.sequence)])
        ..limit(taillePage);
      final page = await q.get();
      for (final l in page) {
        yield _versEntree(l);
      }
      if (page.length < taillePage) return;
      depuis = page.last.sequence + 1;
    }
  }

  @override
  Future<void> ajouter(List<EntreeJournal> entrees) =>
      _base.transaction(() async {
        final der = await derniere();
        var attendue = (der?.sequence ?? 0) + 1;
        for (final e in entrees) {
          if (e.sequence != attendue) {
            throw SequenceInattendue(attendue, e.sequence);
          }
          attendue++;
          await _base
              .into(_base.journal)
              .insert(
                JournalCompanion.insert(
                  sequence: Value(e.sequence),
                  horodatageUs: e.horodatage.microsecondsSinceEpoch,
                  type: e.type,
                  donnees: jsonCanonique(e.donnees),
                  macPrecedent: e.macPrecedent,
                  mac: e.mac,
                ),
              );
        }
      });

  EntreeJournal _versEntree(LigneJournal l) => EntreeJournal(
    sequence: l.sequence,
    horodatage: DateTime.fromMicrosecondsSinceEpoch(
      l.horodatageUs,
      isUtc: true,
    ),
    type: l.type,
    donnees: (jsonDecode(l.donnees) as Map).cast<String, Object?>(),
    macPrecedent: Uint8List.fromList(l.macPrecedent),
    mac: Uint8List.fromList(l.mac),
  );
}
