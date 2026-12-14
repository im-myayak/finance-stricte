import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:cryptography/dart.dart';
import 'package:finance_domain/finance_domain.dart';

import 'calcul_lourd.dart';

/// Paramètres Argon2id (RFC 9106).
final class ParametresArgon2id {
  const ParametresArgon2id({
    required this.memoireKio,
    required this.iterations,
    required this.parallelisme,
  });

  /// PIN : minimum recommandé par OWASP (19 Mio, 2 passes).
  static const pin = ParametresArgon2id(
    memoireKio: 19 * 1024,
    iterations: 2,
    parallelisme: 1,
  );

  /// Sauvegarde : 64 Mio, 3 passes (RFC 9106, 2e choix recommandé). Un seul
  /// fil : Dart pur ne parallélise pas Argon2.
  static const sauvegarde = ParametresArgon2id(
    memoireKio: 64 * 1024,
    iterations: 3,
    parallelisme: 1,
  );

  final int memoireKio;
  final int iterations;
  final int parallelisme;

  String get identifiant =>
      'argon2id-v19-m$memoireKio-t$iterations-p$parallelisme';
}

/// Argon2id → 32 octets, calculé dans un isolat pour ne pas figer l'écran
/// (sur le web, sur le fil principal : voir [calculLourd]).
Future<Uint8List> argon2id(
  List<int> secret,
  List<int> sel,
  ParametresArgon2id p,
) {
  final s = Uint8List.fromList(secret);
  final n = Uint8List.fromList(sel);
  return calculLourd(() async {
    final a = DartArgon2id(
      parallelism: p.parallelisme,
      memory: p.memoireKio,
      iterations: p.iterations,
      hashLength: 32,
    );
    final cle = await a.deriveKey(secretKey: SecretKeyData(s), nonce: n);
    return Uint8List.fromList(await cle.extractBytes());
  });
}

/// [DeriveurPin] du domaine : Argon2id, paramètres [ParametresArgon2id.pin].
final class DeriveurPinArgon2id implements DeriveurPin {
  const DeriveurPinArgon2id([this.p = ParametresArgon2id.pin]);

  final ParametresArgon2id p;

  @override
  String get parametres => p.identifiant;

  @override
  Future<Uint8List> deriver(String pin, Uint8List sel) =>
      argon2id(utf8.encode(pin), sel, p);
}
