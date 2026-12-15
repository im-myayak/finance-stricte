import '../argent/gnf.dart';
import '../temps/jour.dart';

enum TypeCompte {
  especes,
  banque,
  mobileMoney;

  /// Q18 : solde négatif interdit en espèces et Mobile Money.
  bool get decouvertAutorise => this == banque;
}

enum NatureRevenu { salaire, autre }

enum VoieDeblocage { confiance, urgence }

/// Dépense liée à un engagement (Q14) ou à un coffre (Q11).
sealed class LienDepense {
  const LienDepense(this.id);
  final String id;
}

final class LienEngagement extends LienDepense {
  const LienEngagement(super.id);
}

final class LienCoffre extends LienDepense {
  const LienCoffre(super.id);
}

final class Compte {
  Compte(this.id, this.nom, this.type, this.soldeInitial, this.operateur)
    : solde = soldeInitial;
  final String id;
  String nom;
  final TypeCompte type;
  final String? operateur;
  final Gnf soldeInitial;
  Gnf solde;
  bool archive = false;

  /// Q18 : découvert bancaire, à signaler en rouge.
  bool get enDecouvert => solde.estNegatif;
}

final class Categorie {
  Categorie(this.id, this.nom, this.frais);
  final String id;
  final String nom;
  final bool frais;
  bool archive = false;

  /// Historique des plafonds : (effet, montant), dans l'ordre.
  final List<(Jour, Gnf)> plafonds = [];

  /// Plafond applicable à [p] : dernier plafond pris en effet avant la fin
  /// de la période (une baisse en cours de période s'applique à toute la
  /// période ; une hausse différée ne prend effet qu'à la suivante).
  Gnf plafondPour(PeriodeDePaie p) {
    var r = Gnf.zero;
    for (final (effet, montant) in plafonds) {
      if (effet < p.fin) r = montant;
    }
    return r;
  }
}

final class Engagement {
  Engagement(
    this.id,
    this.nom,
    this.montant,
    this.jourDuMois,
    this.compte,
    this.creeLe,
  );
  final String id;
  final String nom;
  final Gnf montant;
  final int jourDuMois;
  final String compte;
  final Jour creeLe;
  Jour? arreteLe;

  /// Réserve R1 constituée et pas encore payée.
  Gnf reserve = Gnf.zero;

  /// Total des dépenses liées non annulées (US-08 : statut des échéances).
  Gnf totalPaye = Gnf.zero;

  bool actifPendant(PeriodeDePaie p) => arreteLe == null || arreteLe! > p.debut;
}

final class Coffre {
  Coffre(
    this.id,
    this.nom,
    this.objectif,
    this.echeance,
    this.versementMensuel,
    this.creeLe,
  );
  final String id;
  final String nom;
  Gnf objectif;
  Jour echeance;
  Gnf versementMensuel;
  final Jour creeLe;
  Gnf solde = Gnf.zero;

  /// Q11 : libéré par l'utilisateur après une échéance sans objectif atteint.
  bool libere = false;

  bool get objectifAtteint => solde >= objectif;

  /// À terme (R3) : objectif atteint ou libéré. L'argent n'en sort plus que
  /// par une dépense liée.
  bool get aTerme => libere || objectifAtteint;

  /// Échéance passée sans objectif atteint : l'utilisateur doit choisir
  /// prolonger ou libérer. Exige une horloge fiable (Q19).
  bool echeanceDepassee(Jour aujourdhui, {required bool horlogeFiable}) =>
      horlogeFiable && !aTerme && aujourdhui >= echeance;
}

/// Personne de confiance désignée, active à partir de [effet].
final class PersonneDeConfiance {
  const PersonneDeConfiance(this.id, this.nom, this.effet);
  final String id;
  final String nom;
  final Jour effet;
}

/// US-06 : versement mensuel qui atteint [objectif] à [echeance], en partant
/// de [deja]. Nombre de mois entiers entre [depuis] et [echeance] (au moins
/// un), arrondi vers le haut : l'objectif n'est jamais manqué d'un franc.
Gnf versementMensuelCalcule({
  required Gnf objectif,
  required Jour depuis,
  required Jour echeance,
  Gnf deja = Gnf.zero,
}) {
  final reste = objectif - deja;
  if (!reste.estPositif) return Gnf.zero;
  var mois = (echeance.annee - depuis.annee) * 12 + echeance.mois - depuis.mois;
  if (echeance.jour < depuis.jour) mois--;
  if (mois < 1) mois = 1;
  return Gnf((reste.valeur + mois - 1) ~/ mois);
}
