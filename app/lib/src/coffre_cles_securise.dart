import 'package:finance_data/finance_data.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// [CoffreCles] adossé au Keystore Android et au Keychain iOS.
final class CoffreClesSecurise implements CoffreCles {
  CoffreClesSecurise([FlutterSecureStorage? stockage])
    : _stockage =
          stockage ??
          const FlutterSecureStorage(
            aOptions: AndroidOptions(
              // Par défaut, une erreur de lecture efface tout le stockage :
              // on perdrait la clé, donc la base. On préfère l'erreur.
              resetOnError: false,
            ),
            iOptions: IOSOptions(
              // Jamais synchronisée dans iCloud ni restaurée sur un autre
              // appareil ; lisible après le premier déverrouillage.
              accessibility: KeychainAccessibility.first_unlock_this_device,
              synchronizable: false,
            ),
          );

  final FlutterSecureStorage _stockage;

  @override
  Future<String?> lire(String nom) => _stockage.read(key: nom);

  @override
  Future<void> ecrire(String nom, String valeur) =>
      _stockage.write(key: nom, value: valeur);

  @override
  Future<void> supprimer(String nom) => _stockage.delete(key: nom);
}
