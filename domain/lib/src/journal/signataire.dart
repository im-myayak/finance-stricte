import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// Port : calcule le MAC des entrées du journal.
///
/// En production, la clé HMAC vit dans le Keystore / Keychain et ne quitte
/// pas le téléphone (lot 3). Le domaine ne voit jamais la clé.
abstract interface class SignataireJournal {
  Future<Uint8List> signer(Uint8List message);
}

/// HMAC-SHA256 logiciel, clé en mémoire. Pour les tests et en attendant
/// l'implémentation adossée au Keystore.
final class SignataireHmacSha256 implements SignataireJournal {
  SignataireHmacSha256(List<int> cle) : _hmac = Hmac(sha256, cle) {
    if (cle.length < 32) {
      throw ArgumentError('La clé HMAC doit faire au moins 32 octets.');
    }
  }

  final Hmac _hmac;

  @override
  Future<Uint8List> signer(Uint8List message) async =>
      Uint8List.fromList(_hmac.convert(message).bytes);

  @override
  String toString() => 'SignataireHmacSha256(***)';
}
