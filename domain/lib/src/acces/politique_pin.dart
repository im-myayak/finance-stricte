/// Raison du refus d'un nouveau PIN.
enum RaisonPinRefuse {
  /// Pas exactement 6 chiffres (US-01).
  format('Le code doit faire exactement 6 chiffres.'),

  /// Motif répété : 111111, 121212, 123123.
  motifRepete('Code trop simple : motif répété.'),

  /// Suite : 123456, 654321, 345678…
  suite('Code trop simple : suite de chiffres.');

  const RaisonPinRefuse(this.libelle);
  final String libelle;
}

/// Nouveau PIN refusé par la politique.
final class PinRefuse implements Exception {
  const PinRefuse(this.raison);
  final RaisonPinRefuse raison;

  @override
  String toString() => 'PinRefuse(${raison.name})';
}

/// Longueur imposée par le CDC (US-01).
const int longueurPin = 6;

/// Lève [PinRefuse] si [pin] n'est pas un PIN acceptable.
///
/// Sur un million de codes, on écarte les quelques dizaines qu'un proche
/// essaierait en premier.
void validerNouveauPin(String pin) {
  if (!RegExp('^[0-9]{$longueurPin}\$').hasMatch(pin)) {
    throw const PinRefuse(RaisonPinRefuse.format);
  }
  for (final periode in [1, 2, 3]) {
    var repete = true;
    for (var i = periode; i < pin.length; i++) {
      if (pin[i] != pin[i - periode]) {
        repete = false;
        break;
      }
    }
    if (repete) throw const PinRefuse(RaisonPinRefuse.motifRepete);
  }
  final c = pin.codeUnits;
  for (final pas in [1, -1]) {
    var suite = true;
    for (var i = 1; i < c.length; i++) {
      if (c[i] - c[i - 1] != pas) {
        suite = false;
        break;
      }
    }
    if (suite) throw const PinRefuse(RaisonPinRefuse.suite);
  }
}
