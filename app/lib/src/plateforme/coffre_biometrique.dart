import 'package:finance_domain/finance_domain.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';

/// [CoffreBiometrique] adossé à une clé Keystore / Keychain liée à la
/// biométrie (ADR 0010) : le jeton n'est déchiffrable qu'après une
/// authentification biométrique, à chaque lecture.
///
/// - Android : clé AES du Keystore créée avec authentification requise,
///   biométrie forte (classe 3) seulement, nouvelle invite à chaque lecture.
/// - iOS : élément du Keychain protégé par `biometryCurrentSet` (un nouveau
///   visage ou doigt enrôlé invalide le jeton), lié à l'appareil et
///   disponible seulement si un code de déverrouillage est défini.
final class CoffreBiometriquePlateforme implements CoffreBiometrique {
  CoffreBiometriquePlateforme({
    FlutterSecureStorage? stockage,
    LocalAuthentication? auth,
  }) : _stockage = stockage ?? _defaut,
       _auth = auth ?? LocalAuthentication();

  static const String _cle = 'jeton_biometrique_v1';

  static const _defaut = FlutterSecureStorage(
    aOptions: AndroidOptions.biometric(
      enforceBiometrics: true,
      requireBiometricsPerOperation: true,
      biometricType: AndroidBiometricType.strongBiometricOnly,
      resetOnError: false,
      storageNamespace: 'biometrie',
      biometricPromptTitle: 'Déverrouiller Finance stricte',
      biometricPromptSubtitle: 'Utilisez votre empreinte ou votre visage',
      biometricPromptNegativeButton: 'Utiliser le code',
    ),
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.passcode,
      accessControlFlags: [AccessControlFlag.biometryCurrentSet],
      synchronizable: false,
      accountName: 'biometrie',
    ),
  );

  final FlutterSecureStorage _stockage;
  final LocalAuthentication _auth;

  @override
  Future<bool> disponible() async {
    try {
      final types = await _auth.getAvailableBiometrics();
      return types.contains(BiometricType.strong) ||
          types.contains(BiometricType.face) ||
          types.contains(BiometricType.fingerprint);
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<void> enregistrer(String jeton) =>
      _stockage.write(key: _cle, value: jeton);

  @override
  Future<String?> lire() async {
    try {
      return await _stockage.read(key: _cle);
    } on PlatformException {
      // Invite annulée, biométrie refusée ou clé invalidée (nouvel enrôlement).
      return null;
    }
  }

  @override
  Future<void> effacer() async {
    try {
      await _stockage.delete(key: _cle);
    } on PlatformException {
      // Déjà absent ou clé invalidée : rien à effacer.
    }
  }
}
