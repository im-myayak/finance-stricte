import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Réglages de sécurité natifs (MainActivity / AppDelegate).
abstract interface class SecuritePlateforme {
  /// iOS : exclut le fichier [chemin] de la sauvegarde iCloud / iTunes
  /// (`NSURLIsExcludedFromBackupKey`). Android : déjà exclu par le
  /// manifeste (ADR 0005). Web : rien à faire (pas de fichier).
  Future<void> exclureDeLaSauvegarde(String? chemin);
}

final class SecuritePlateformeNative implements SecuritePlateforme {
  const SecuritePlateformeNative();

  static const canal = MethodChannel('finance_stricte/securite');

  @override
  Future<void> exclureDeLaSauvegarde(String? chemin) async {
    if (kIsWeb || chemin == null) return;
    if (defaultTargetPlatform != TargetPlatform.iOS) return;
    await canal.invokeMethod<void>('exclureDeLaSauvegarde', chemin);
  }
}
