import 'package:finance_domain/finance_domain.dart';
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

/// Q21 : sonde root / jailbreak native (MainActivity / AppDelegate), sans
/// bibliothèque tierce ni réseau. Web et bureau : rien à sonder (le web a
/// déjà la voie d'urgence fermée, ADR 0012).
final class SondeIntegriteNative implements SondeIntegrite {
  const SondeIntegriteNative();

  @override
  Future<Set<IndiceCompromission>> indices() async {
    if (kIsWeb) return const {};
    if (defaultTargetPlatform != TargetPlatform.android &&
        defaultTargetPlatform != TargetPlatform.iOS) {
      return const {};
    }
    final noms = await SecuritePlateformeNative.canal.invokeListMethod<String>(
      'indicesIntegrite',
    );
    if (noms == null) return const {IndiceCompromission.erreurSonde};
    return {
      for (final n in noms)
        IndiceCompromission.values.asNameMap()[n] ??
            IndiceCompromission.erreurSonde,
    };
  }
}
