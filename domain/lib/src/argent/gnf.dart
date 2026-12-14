/// Montant en francs guinéens, entier signé sur 64 bits.
///
/// Le GNF n'a pas de subdivision : aucune décimale, jamais de `double`.
/// Toute opération qui sortirait de l'intervalle int64 lève
/// [DepassementCapaciteGnf] au lieu de boucler silencieusement (le type `int`
/// de Dart natif déborde sans erreur).
final class Gnf implements Comparable<Gnf> {
  const Gnf(this.valeur);

  static const Gnf zero = Gnf(0);

  static const int _min = -0x8000000000000000;
  // Pas de littéral 0x7FFF… : dart2js refuse de compiler un entier non
  // représentable en double. Le web n'exécute que la version WebAssembly
  // (int64 exact) ; la version JavaScript refuse de démarrer (ADR 0012).
  static const int _max = ~_min;

  /// Valeur brute en GNF.
  final int valeur;

  bool get estNul => valeur == 0;
  bool get estPositif => valeur > 0;
  bool get estNegatif => valeur < 0;

  Gnf operator +(Gnf autre) {
    final r = valeur + autre.valeur;
    // Débordement si les deux opérandes ont le même signe et le résultat
    // un signe différent.
    if (((valeur ^ r) & (autre.valeur ^ r)) < 0) {
      throw const DepassementCapaciteGnf('addition');
    }
    return Gnf(r);
  }

  Gnf operator -(Gnf autre) {
    final r = valeur - autre.valeur;
    if (((valeur ^ autre.valeur) & (valeur ^ r)) < 0) {
      throw const DepassementCapaciteGnf('soustraction');
    }
    return Gnf(r);
  }

  Gnf operator -() {
    if (valeur == _min) throw const DepassementCapaciteGnf('négation');
    return Gnf(-valeur);
  }

  /// Multiplie par un entier (ex. versement mensuel × nombre de mois).
  Gnf fois(int facteur) {
    final r = BigInt.from(valeur) * BigInt.from(facteur);
    return Gnf(_versInt64(r, 'multiplication'));
  }

  /// [pourcent] % du montant (0 à 100), avec un arrondi choisi par l'appelant.
  ///
  /// Le domaine n'arrondit jamais implicitement : chaque règle décide dans quel
  /// sens arrondir (ex. R1 arrondit la part épargnée vers le haut).
  Gnf pourcentage(int pourcent, {required Arrondi arrondi}) {
    if (pourcent < 0 || pourcent > 100) {
      throw ArgumentError.value(
        pourcent,
        'pourcent',
        'doit être entre 0 et 100',
      );
    }
    final n = BigInt.from(valeur) * BigInt.from(pourcent);
    final cent = BigInt.from(100);
    // `~/` sur BigInt tronque vers zéro ; on corrige pour obtenir
    // plancher ou plafond.
    var q = n ~/ cent;
    final reste = n - q * cent;
    if (reste != BigInt.zero) {
      if (arrondi == Arrondi.versLeBas && n.isNegative) q -= BigInt.one;
      if (arrondi == Arrondi.versLeHaut && !n.isNegative) q += BigInt.one;
    }
    return Gnf(_versInt64(q, 'pourcentage'));
  }

  bool operator <(Gnf autre) => valeur < autre.valeur;
  bool operator <=(Gnf autre) => valeur <= autre.valeur;
  bool operator >(Gnf autre) => valeur > autre.valeur;
  bool operator >=(Gnf autre) => valeur >= autre.valeur;

  static Gnf min(Gnf a, Gnf b) => a <= b ? a : b;
  static Gnf max(Gnf a, Gnf b) => a >= b ? a : b;

  @override
  int compareTo(Gnf autre) => valeur.compareTo(autre.valeur);

  @override
  bool operator ==(Object other) => other is Gnf && other.valeur == valeur;

  @override
  int get hashCode => valeur.hashCode;

  /// Volontairement opaque : un montant ne doit jamais finir dans un log par
  /// accident (exigence CDC « aucune donnée financière dans les logs »).
  /// Pour l'affichage, utiliser `formaterGnf`.
  @override
  String toString() => 'Gnf(***)';

  static int _versInt64(BigInt v, String operation) {
    if (v > BigInt.from(_max) || v < BigInt.from(_min)) {
      throw DepassementCapaciteGnf(operation);
    }
    return v.toInt();
  }
}

/// Sens d'arrondi, toujours explicite.
enum Arrondi {
  /// Vers moins l'infini (plancher).
  versLeBas,

  /// Vers plus l'infini (plafond).
  versLeHaut,
}

/// Résultat hors de l'intervalle int64. Le message ne contient aucun montant.
final class DepassementCapaciteGnf implements Exception {
  const DepassementCapaciteGnf(this.operation);

  final String operation;

  @override
  String toString() => 'DepassementCapaciteGnf: $operation hors int64';
}
