import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import '../acces/deriveur_argon2id.dart';

/// Le fichier n'est pas une sauvegarde lisible (format, version, taille ou
/// paramètres hors limites).
final class SauvegardeIllisible implements Exception {
  const SauvegardeIllisible(this.raison);
  final String raison;

  @override
  String toString() => 'SauvegardeIllisible: $raison';
}

/// AES-GCM refuse le déchiffrement : mot de passe faux ou fichier modifié
/// (les deux sont indiscernables, et c'est voulu).
final class MotDePasseIncorrect implements Exception {
  const MotDePasseIncorrect();

  @override
  String toString() => 'MotDePasseIncorrect';
}

/// Mot de passe de sauvegarde trop faible.
final class MotDePasseTropFaible implements Exception {
  const MotDePasseTropFaible();

  @override
  String toString() => 'MotDePasseTropFaible';
}

/// Longueur minimale du mot de passe de sauvegarde : le fichier peut être
/// attaqué hors-ligne, sans limite d'essais.
const int longueurMinimaleMotDePasse = 12;

void validerMotDePasseSauvegarde(String motDePasse) {
  if (motDePasse.runes.length < longueurMinimaleMotDePasse ||
      motDePasse.trim().isEmpty) {
    throw const MotDePasseTropFaible();
  }
}

/// Enveloppe chiffrée d'une sauvegarde (ADR 0010).
///
/// ```
/// « FSTRICTE » (8) | version (1) | mémoire Kio (4) | passes (4) |
/// parallélisme (1) | sel (16) | nonce (12) | chiffré AES-256-GCM + tag (16)
/// ```
/// Clé = Argon2id(mot de passe, sel). L'en-tête entier est la donnée
/// associée (AAD) : modifier un paramètre fait échouer le déchiffrement.
abstract final class EnveloppeSauvegarde {
  static final Uint8List magie = Uint8List.fromList(utf8.encode('FSTRICTE'));
  static const int version = 1;
  static const int tailleEnTete = 8 + 1 + 4 + 4 + 1 + 16 + 12;
  static const int tailleMaximale = 64 * 1024 * 1024;

  // Bornes à la lecture : un fichier piégé ne doit pas pouvoir exiger
  // 4 Gio de mémoire ou des heures de calcul.
  static const int memoireMinKio = 19 * 1024;
  static const int memoireMaxKio = 256 * 1024;
  static const int passesMax = 10;
  static const int parallelismeMax = 4;

  static final AesGcm _aes = AesGcm.with256bits();

  static Future<Uint8List> chiffrer(
    List<int> clair,
    String motDePasse, {
    ParametresArgon2id p = ParametresArgon2id.sauvegarde,
    Random? aleatoire,
  }) async {
    validerMotDePasseSauvegarde(motDePasse);
    final r = aleatoire ?? Random.secure();
    final sel = List.generate(16, (_) => r.nextInt(256));
    final nonce = List.generate(12, (_) => r.nextInt(256));
    final entete = BytesBuilder()
      ..add(magie)
      ..addByte(version)
      ..add(_u32(p.memoireKio))
      ..add(_u32(p.iterations))
      ..addByte(p.parallelisme)
      ..add(sel)
      ..add(nonce);
    final aad = entete.toBytes();
    final cle = await argon2id(utf8.encode(motDePasse), sel, p);
    final boite = await _aes.encrypt(
      clair,
      secretKey: SecretKeyData(cle),
      nonce: nonce,
      aad: aad,
    );
    return (BytesBuilder(copy: false)
          ..add(aad)
          ..add(boite.cipherText)
          ..add(boite.mac.bytes))
        .toBytes();
  }

  static Future<Uint8List> dechiffrer(
    Uint8List fichier,
    String motDePasse,
  ) async {
    if (fichier.length > tailleMaximale) {
      throw const SauvegardeIllisible('fichier trop gros');
    }
    if (fichier.length < tailleEnTete + 16) {
      throw const SauvegardeIllisible('fichier trop court');
    }
    for (var i = 0; i < magie.length; i++) {
      if (fichier[i] != magie[i]) {
        throw const SauvegardeIllisible('pas une sauvegarde');
      }
    }
    if (fichier[8] != version) {
      throw const SauvegardeIllisible('version non prise en charge');
    }
    final d = ByteData.sublistView(fichier);
    final p = ParametresArgon2id(
      memoireKio: d.getUint32(9),
      iterations: d.getUint32(13),
      parallelisme: fichier[17],
    );
    if (p.memoireKio < memoireMinKio ||
        p.memoireKio > memoireMaxKio ||
        p.iterations < 1 ||
        p.iterations > passesMax ||
        p.parallelisme < 1 ||
        p.parallelisme > parallelismeMax) {
      throw const SauvegardeIllisible('paramètres hors limites');
    }
    final sel = fichier.sublist(18, 34);
    final nonce = fichier.sublist(34, tailleEnTete);
    final aad = fichier.sublist(0, tailleEnTete);
    final chiffre = fichier.sublist(tailleEnTete, fichier.length - 16);
    final tag = fichier.sublist(fichier.length - 16);
    final cle = await argon2id(utf8.encode(motDePasse), sel, p);
    try {
      final clair = await _aes.decrypt(
        SecretBox(chiffre, nonce: nonce, mac: Mac(tag)),
        secretKey: SecretKeyData(cle),
        aad: aad,
      );
      return Uint8List.fromList(clair);
    } on SecretBoxAuthenticationError {
      throw const MotDePasseIncorrect();
    }
  }

  static Uint8List _u32(int v) =>
      (ByteData(4)..setUint32(0, v)).buffer.asUint8List();
}
