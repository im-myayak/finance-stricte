/// Date civile sans heure (UTC = heure de Conakry, sans heure d'été).
final class Jour implements Comparable<Jour> {
  factory Jour(int annee, int mois, int jour) {
    final d = DateTime.utc(annee, mois, jour);
    if (d.year != annee || d.month != mois || d.day != jour) {
      throw ArgumentError('Date invalide : $annee-$mois-$jour');
    }
    return Jour._(annee, mois, jour);
  }

  const Jour._(this.annee, this.mois, this.jour);

  factory Jour.depuisInstant(DateTime instant) {
    final u = instant.toUtc();
    return Jour._(u.year, u.month, u.day);
  }

  /// Lit `AAAA-MM-JJ`.
  factory Jour.iso(String texte) {
    final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(texte);
    if (m == null) throw FormatException('Date ISO invalide', texte);
    return Jour(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
  }

  final int annee;
  final int mois;
  final int jour;

  DateTime get _utc => DateTime.utc(annee, mois, jour);

  Jour ajouterJours(int n) => Jour.depuisInstant(_utc.add(Duration(days: n)));

  /// Nombre de jours du mois [mois] de [annee].
  static int joursDansLeMois(int annee, int mois) =>
      DateTime.utc(annee, mois + 1, 0).day;

  /// Jour [jourVoulu] du mois donné, ramené au dernier jour si le mois est
  /// plus court (ex. 31 → 28 février).
  static Jour borne(int annee, int mois, int jourVoulu) {
    final d = DateTime.utc(annee, mois);
    final dernier = joursDansLeMois(d.year, d.month);
    return Jour(d.year, d.month, jourVoulu > dernier ? dernier : jourVoulu);
  }

  /// Trimestre civil, ex. `2026-T4` (quota d'urgence, Q9).
  String get trimestre => '$annee-T${(mois - 1) ~/ 3 + 1}';

  String get iso =>
      '${annee.toString().padLeft(4, '0')}-'
      '${mois.toString().padLeft(2, '0')}-'
      '${jour.toString().padLeft(2, '0')}';

  bool operator <(Jour o) => compareTo(o) < 0;
  bool operator <=(Jour o) => compareTo(o) <= 0;
  bool operator >(Jour o) => compareTo(o) > 0;
  bool operator >=(Jour o) => compareTo(o) >= 0;

  @override
  int compareTo(Jour o) => _utc.compareTo(o._utc);

  @override
  bool operator ==(Object other) =>
      other is Jour &&
      other.annee == annee &&
      other.mois == mois &&
      other.jour == jour;

  @override
  int get hashCode => Object.hash(annee, mois, jour);

  @override
  String toString() => iso;
}

/// Période de paie (Q5) : du jour de paie inclus au jour de paie suivant
/// exclu. Un jour de paie au-delà de la fin du mois est ramené au dernier
/// jour du mois.
final class PeriodeDePaie {
  const PeriodeDePaie._(this.debut, this.fin, this.jourDePaie);

  factory PeriodeDePaie.contenant(Jour j, int jourDePaie) {
    if (jourDePaie < 1 || jourDePaie > 31) {
      throw ArgumentError.value(jourDePaie, 'jourDePaie', 'entre 1 et 31');
    }
    var debut = Jour.borne(j.annee, j.mois, jourDePaie);
    if (j < debut) debut = Jour.borne(j.annee, j.mois - 1, jourDePaie);
    final fin = Jour.borne(debut.annee, debut.mois + 1, jourDePaie);
    return PeriodeDePaie._(debut, fin, jourDePaie);
  }

  /// Période de transition après un changement du jour de paie : commence à
  /// la fin de l'ancienne période et finit au nouveau jour de paie, au moins
  /// 15 jours plus tard. Une période ne peut donc pas être raccourcie pour
  /// remettre les plafonds à zéro.
  factory PeriodeDePaie.transition(Jour debut, int nouveauJour) {
    if (nouveauJour < 1 || nouveauJour > 31) {
      throw ArgumentError.value(nouveauJour, 'nouveauJour', 'entre 1 et 31');
    }
    final minimum = debut.ajouterJours(15);
    var mois = debut.mois;
    var fin = Jour.borne(debut.annee, mois, nouveauJour);
    while (fin < minimum) {
      mois++;
      fin = Jour.borne(debut.annee, mois, nouveauJour);
    }
    return PeriodeDePaie._(debut, fin, nouveauJour);
  }

  /// Premier jour inclus.
  final Jour debut;

  /// Premier jour de la période suivante (exclu).
  final Jour fin;
  final int jourDePaie;

  /// Identifiant stable : date de début ISO.
  String get cle => debut.iso;

  bool contient(Jour j) => j >= debut && j < fin;

  PeriodeDePaie get suivante => PeriodeDePaie.contenant(fin, jourDePaie);

  @override
  bool operator ==(Object other) =>
      other is PeriodeDePaie && other.debut == debut && other.fin == fin;

  @override
  int get hashCode => Object.hash(debut, fin);

  @override
  String toString() => 'PeriodeDePaie(${debut.iso} → ${fin.iso})';
}
