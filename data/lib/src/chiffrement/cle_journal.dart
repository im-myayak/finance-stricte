import 'dart:math';

import 'package:finance_domain/finance_domain.dart';

import 'cle_base.dart';

/// La clé HMAC stockée n'est pas lisible.
final class CleJournalCorrompue implements Exception {
  const CleJournalCorrompue();

  @override
  String toString() => 'CleJournalCorrompue: entrée du coffre illisible';
}

/// Clé HMAC du journal (ADR 0007), 256 bits, dans le Keystore / Keychain.
///
/// Comme la clé de la base, elle n'est jamais régénérée si elle est
/// illisible : ce serait rendre tout le journal invérifiable. Elle ne quitte
/// le téléphone que dans une sauvegarde chiffrée (ADR 0010).
final class GestionnaireCleJournal {
  GestionnaireCleJournal(this._coffre, {Random? aleatoire})
    : _aleatoire = aleatoire ?? Random.secure();

  static const String nomEntree = 'cle_journal_v1';
  static const int taille = 32;

  final CoffreCles _coffre;
  final Random _aleatoire;

  Future<List<int>> obtenirOuCreer() async {
    final existante = await _coffre.lire(nomEntree);
    if (existante != null) {
      final cle = depuisHex(existante);
      if (cle == null) throw const CleJournalCorrompue();
      return cle;
    }
    final cle = List.generate(taille, (_) => _aleatoire.nextInt(256));
    await _coffre.ecrire(nomEntree, hex(cle));
    return cle;
  }

  /// Signataire du journal adossé à la clé du coffre.
  Future<SignataireJournal> signataire() async =>
      SignataireHmacSha256(await obtenirOuCreer());

  /// Restauration : la clé de la sauvegarde remplace celle du téléphone.
  Future<void> remplacer(List<int> cle) async {
    if (cle.length != taille) throw ArgumentError('Clé HMAC invalide.');
    await _coffre.ecrire(nomEntree, hex(cle));
  }

  static List<int>? depuisHex(String h) {
    if (!RegExp('^[0-9a-f]{${taille * 2}}\$').hasMatch(h)) return null;
    return [
      for (var i = 0; i < h.length; i += 2)
        int.parse(h.substring(i, i + 2), radix: 16),
    ];
  }
}
