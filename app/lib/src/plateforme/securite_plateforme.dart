import 'dart:io';

import 'package:flutter/services.dart';

/// Réglages de sécurité natifs (MainActivity / AppDelegate).
abstract interface class SecuritePlateforme {
  /// iOS : exclut le fichier de la sauvegarde iCloud / iTunes
  /// (`NSURLIsExcludedFromBackupKey`). Android : déjà exclu par le
  /// manifeste (ADR 0005).
  Future<void> exclureDeLaSauvegarde(File fichier);
}

final class SecuritePlateformeNative implements SecuritePlateforme {
  const SecuritePlateformeNative();

  static const canal = MethodChannel('finance_stricte/securite');

  @override
  Future<void> exclureDeLaSauvegarde(File fichier) async {
    if (!Platform.isIOS) return;
    await canal.invokeMethod<void>('exclureDeLaSauvegarde', fichier.path);
  }
}
