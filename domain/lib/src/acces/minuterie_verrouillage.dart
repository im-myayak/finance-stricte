final Stopwatch _chrono = Stopwatch()..start();
Duration _tempsMonotone() => _chrono.elapsed;

/// Verrouillage automatique après [delai] en arrière-plan (US-01 : 60 s).
///
/// Mesure le temps avec une horloge monotone (indépendante de l'heure du
/// téléphone) : avancer ou reculer l'heure ne change rien.
final class MinuterieVerrouillage {
  MinuterieVerrouillage({
    this.delai = const Duration(seconds: 60),
    Duration Function()? monotone,
  }) : _monotone = monotone ?? _defaut;

  static Duration _defaut() => _tempsMonotone();

  final Duration delai;
  final Duration Function() _monotone;
  Duration? _depart;

  /// L'app passe en arrière-plan (ou devient invisible).
  void arrierePlan() => _depart ??= _monotone();

  /// L'app revient au premier plan : `true` s'il faut verrouiller.
  bool premierPlan() {
    final depart = _depart;
    _depart = null;
    return depart != null && _monotone() - depart >= delai;
  }
}
