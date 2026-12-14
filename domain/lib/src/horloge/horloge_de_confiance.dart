import '../ports/stockage_securise.dart';

/// Port : heure du système (modifiable par l'utilisateur).
abstract interface class HeureSysteme {
  DateTime maintenant();
}

/// Port : heure réseau, ou `null` sans connexion (Q19).
abstract interface class HeureReseau {
  Future<DateTime?> heureReseau();
}

/// Fiabilité de l'horloge pour les opérations sensibles R3/R4.
enum FiabiliteHorloge {
  /// L'heure système concorde avec l'heure réseau.
  verifieeReseau,

  /// Pas de réseau : limite acceptée (Q19), l'heure système fait foi.
  horsLigne,

  /// Écart avec l'heure réseau au-delà de la tolérance : R3/R4 bloqués.
  ecartSuspect;

  bool get autoriseOperationSensible => this != ecartSuspect;
}

/// L'heure système est antérieure à la plus grande date déjà vue.
final class HorlogeReculee implements Exception {
  const HorlogeReculee();

  @override
  String toString() => "HorlogeReculee: l'heure du téléphone a été reculée";
}

/// Horloge de confiance (TrustedClock).
///
/// - Refuse tout recul au-delà de [toleranceRecul] par rapport à la plus
///   grande date vue, mémorisée dans le stockage sécurisé.
/// - [fiabilite] compare à l'heure réseau quand elle est disponible
///   (Q19) : au-delà de [ecartTolere], R3 et R4 sont bloqués.
/// - Hors-ligne, une avance de date reste indétectable (limite acceptée).
final class HorlogeDeConfiance {
  HorlogeDeConfiance({
    required this._systeme,
    required this._reseau,
    required this._stockage,
    required this.ecartTolere,
    required this.toleranceRecul,
  });

  static const String cleMaxVue = 'horloge.max_vue_us';

  final HeureSysteme _systeme;
  final HeureReseau _reseau;
  final StockageSecurise _stockage;
  final Duration ecartTolere;
  final Duration toleranceRecul;

  /// Instant courant, UTC, jamais antérieur à un instant déjà rendu.
  Future<DateTime> maintenant() async {
    final sys = _systeme.maintenant().toUtc();
    final brut = await _stockage.lire(cleMaxVue);
    final maxVue = brut == null
        ? null
        : DateTime.fromMicrosecondsSinceEpoch(int.parse(brut), isUtc: true);
    if (maxVue != null) {
      if (sys.isBefore(maxVue.subtract(toleranceRecul))) {
        throw const HorlogeReculee();
      }
      if (!sys.isAfter(maxVue)) return maxVue;
    }
    await _stockage.ecrire(cleMaxVue, sys.microsecondsSinceEpoch.toString());
    return sys;
  }

  /// Comme [maintenant], sans jamais lever : si l'heure a reculé, rend la
  /// plus grande date vue (le temps « s'arrête » jusqu'à ce que l'heure
  /// rattrape). Sert aux attentes qui ne doivent pas expirer en reculant
  /// l'heure, sans enfermer l'utilisateur hors de l'app.
  Future<DateTime> instantMinimal() async {
    try {
      return await maintenant();
    } on HorlogeReculee {
      final brut = await _stockage.lire(cleMaxVue);
      return DateTime.fromMicrosecondsSinceEpoch(int.parse(brut!), isUtc: true);
    }
  }

  Future<FiabiliteHorloge> fiabilite() async {
    final reseau = await _reseau.heureReseau();
    if (reseau == null) return FiabiliteHorloge.horsLigne;
    final ecart = _systeme
        .maintenant()
        .toUtc()
        .difference(reseau.toUtc())
        .abs();
    return ecart > ecartTolere
        ? FiabiliteHorloge.ecartSuspect
        : FiabiliteHorloge.verifieeReseau;
  }
}
