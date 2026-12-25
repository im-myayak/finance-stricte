/// Notification locale à planifier (US-08, rappel la veille d'une échéance).
final class RappelPlanifie {
  const RappelPlanifie({
    required this.id,
    required this.quand,
    required this.titre,
    required this.corps,
  });

  /// Identifiant stable (31 bits) : replanifier remplace sans doublon.
  final int id;

  /// Instant de la notification, UTC (heure de Conakry).
  final DateTime quand;
  final String titre;
  final String corps;
}

/// Notifications locales, sans serveur (CDC : flutter_local_notifications).
abstract interface class PlanificateurRappels {
  /// Faux si l'appareil ne sait pas planifier (navigateur, ADR 0014).
  bool get disponible;

  /// Notifications autorisées par l'utilisateur.
  Future<bool> autorise();

  /// Demande l'autorisation (Android 13+, iOS). Renvoie l'état final.
  Future<bool> demanderAutorisation();

  /// Remplace toutes les notifications planifiées par [rappels].
  Future<void> remplacer(List<RappelPlanifie> rappels);
}

/// Navigateur : aucune planification possible hors de l'onglet ouvert ;
/// les échéances restent signalées dans l'app.
final class SansRappels implements PlanificateurRappels {
  const SansRappels();

  @override
  bool get disponible => false;

  @override
  Future<bool> autorise() async => false;

  @override
  Future<bool> demanderAutorisation() async => false;

  @override
  Future<void> remplacer(List<RappelPlanifie> rappels) async {}
}
