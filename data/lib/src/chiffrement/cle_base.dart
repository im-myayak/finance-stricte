import 'dart:math';
import 'dart:typed_data';

import 'package:finance_domain/finance_domain.dart';

/// Stockage sécurisé des secrets (Keystore Android / Keychain iOS).
///
/// L'implémentation réelle (flutter_secure_storage) vit dans `app/` pour que
/// cette couche reste en Dart pur et testable sans Flutter. C'est aussi le
/// [StockageSecurise] du domaine (Q17, horloge, accès).
abstract interface class CoffreCles implements StockageSecurise {}

/// Clé de chiffrement de la base : 256 bits aléatoires.
final class CleBase {
  CleBase(List<int> octets)
    : octets = Uint8List.fromList(octets).asUnmodifiableView() {
    if (octets.length != taille) {
      throw ArgumentError('La clé doit faire $taille octets');
    }
  }

  factory CleBase.depuisHex(String hex) {
    if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(hex)) {
      throw const FormatException('Clé hexadécimale invalide');
    }
    return CleBase([
      for (var i = 0; i < hex.length; i += 2)
        int.parse(hex.substring(i, i + 2), radix: 16),
    ]);
  }

  static const int taille = 32;

  final Uint8List octets;

  String get hex =>
      octets.map((o) => o.toRadixString(16).padLeft(2, '0')).join();

  /// Volontairement opaque : la clé ne doit jamais apparaître dans un log.
  @override
  String toString() => 'CleBase(***)';
}

/// La valeur stockée dans le coffre n'est pas une clé valide.
final class CleBaseCorrompue implements Exception {
  const CleBaseCorrompue();

  @override
  String toString() => 'CleBaseCorrompue: entrée du coffre illisible';
}

/// Obtient la clé de la base, ou la génère au premier lancement.
final class GestionnaireCleBase {
  GestionnaireCleBase(this._coffre, {Random? aleatoire})
    : _aleatoire = aleatoire ?? Random.secure();

  static const String nomEntree = 'cle_base_v1';

  final CoffreCles _coffre;
  final Random _aleatoire;

  Future<CleBase> obtenirOuCreer() async {
    final existante = await _coffre.lire(nomEntree);
    if (existante != null) {
      // On n'écrase jamais une clé illisible : ce serait perdre la base.
      try {
        return CleBase.depuisHex(existante);
      } on FormatException {
        throw const CleBaseCorrompue();
      }
    }
    final cle = CleBase(
      List.generate(CleBase.taille, (_) => _aleatoire.nextInt(256)),
    );
    await _coffre.ecrire(nomEntree, cle.hex);
    return cle;
  }
}
