import 'package:finance_domain/finance_domain.dart';
import 'package:flutter/foundation.dart';

/// Q22 : capture des plantages vers le journal local, sans montants.
///
/// Remplace aussi la sortie console par défaut de Flutter : en version
/// publiée, `FlutterError.presentError` écrirait le message de l'erreur
/// dans logcat / la console système, où un montant pourrait fuiter
/// (CDC « aucune donnée financière dans les logs », MASVS-STORAGE-2).
void installerCapturePlantages(
  JournalPlantages journal, {
  DateTime Function() maintenant = DateTime.now,
  bool afficherEnDebug = kDebugMode,
}) {
  void consigner(Object e, StackTrace? p, String origine) {
    journal.consigner(
      RapportPlantage.depuis(e, p, instant: maintenant(), origine: origine),
    );
  }

  FlutterError.onError = (details) {
    consigner(details.exception, details.stack, 'flutter');
    if (afficherEnDebug) FlutterError.presentError(details);
  };
  PlatformDispatcher.instance.onError = (e, p) {
    consigner(e, p, 'plateforme');
    // Traité : pas de sortie console du moteur en version publiée.
    return !afficherEnDebug;
  };
}
