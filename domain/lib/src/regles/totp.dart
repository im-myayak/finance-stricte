import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import '../ports/stockage_securise.dart';

/// Port : vérifie le code à usage unique d'une personne de confiance (R4).
abstract interface class VerificateurCodeConfiance {
  /// Pas de temps TOTP auquel [code] correspond pour [contactId] à
  /// [instant], ou `null` si le code est faux. L'usage unique (pas déjà
  /// consommé) est contrôlé par le moteur.
  Future<int?> verifier(String contactId, String code, DateTime instant);
}

/// TOTP RFC 6238 (HMAC-SHA1, 6 chiffres, pas de 30 s), compatible avec les
/// applications d'authentification courantes. Vérifié hors-ligne.
///
/// Le secret partagé est enregistré à l'enrôlement (QR code) dans le
/// stockage sécurisé, sous [cleSecret], en hexadécimal.
final class VerificateurTotp implements VerificateurCodeConfiance {
  VerificateurTotp(this._stockage, {this.fenetre = 1});

  final StockageSecurise _stockage;

  /// Pas acceptés de part et d'autre (dérive d'horloge du téléphone du proche).
  final int fenetre;

  static const int pasSecondes = 30;
  static String cleSecret(String contactId) => 'confiance.secret.$contactId';

  static int pasA(DateTime instant) =>
      instant.toUtc().millisecondsSinceEpoch ~/ 1000 ~/ pasSecondes;

  /// Code à 6 chiffres pour [secret] au pas [pas] (RFC 4226 / 6238).
  static String code(List<int> secret, int pas) {
    final compteur = ByteData(8)..setInt64(0, pas);
    final h = Hmac(sha1, secret).convert(compteur.buffer.asUint8List()).bytes;
    final o = h[h.length - 1] & 0x0f;
    final binaire =
        ((h[o] & 0x7f) << 24) |
        ((h[o + 1] & 0xff) << 16) |
        ((h[o + 2] & 0xff) << 8) |
        (h[o + 3] & 0xff);
    return (binaire % 1000000).toString().padLeft(6, '0');
  }

  @override
  Future<int?> verifier(String contactId, String code, DateTime instant) async {
    if (!RegExp(r'^\d{6}$').hasMatch(code)) return null;
    final hexa = await _stockage.lire(cleSecret(contactId));
    if (hexa == null || hexa.isEmpty || hexa.length.isOdd) return null;
    final secret = [
      for (var i = 0; i < hexa.length; i += 2)
        int.parse(hexa.substring(i, i + 2), radix: 16),
    ];
    final centre = pasA(instant);
    for (var d = -fenetre; d <= fenetre; d++) {
      if (VerificateurTotp.code(secret, centre + d) == code) return centre + d;
    }
    return null;
  }
}
