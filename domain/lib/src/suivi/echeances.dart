import '../argent/gnf.dart';
import '../regles/etat.dart';
import '../regles/modele.dart';
import '../temps/jour.dart';

/// Statut d'un engagement fixe au jour donné (US-08).
enum EtatEcheance {
  /// Aucune échéance encore arrivée.
  aVenir,

  /// L'échéance tombe aujourd'hui et n'est pas couverte.
  aPayerAujourdhui,

  /// Au moins une échéance passée n'est pas couverte.
  enRetard,

  /// Toutes les échéances arrivées sont couvertes (ou la prochaine est
  /// payée d'avance).
  paye,

  /// Engagement arrêté, tout est couvert : plus rien à payer.
  termine,
}

final class StatutEcheances {
  const StatutEcheances({
    required this.etat,
    required this.prochaine,
    required this.resteDu,
    required this.echeancesEnRetard,
  });

  final EtatEcheance etat;

  /// Première échéance non couverte (passée si en retard), `null` si
  /// l'engagement est terminé.
  final Jour? prochaine;

  /// Montant dû à ce jour (échéances arrivées, moins les paiements).
  final Gnf resteDu;

  /// Échéances passées (avant aujourd'hui) non couvertes.
  final int echeancesEnRetard;
}

/// Échéances de [g] dans l'ordre : le jour du mois [Engagement.jourDuMois]
/// (ramené au dernier jour des mois courts), à partir de la création et
/// avant l'arrêt éventuel.
Iterable<Jour> echeances(Engagement g) sync* {
  var annee = g.creeLe.annee;
  var mois = g.creeLe.mois;
  while (true) {
    final j = Jour.borne(annee, mois, g.jourDuMois);
    if (g.arreteLe != null && j >= g.arreteLe!) return;
    if (j >= g.creeLe) yield j;
    mois++;
    if (mois > 12) {
      mois = 1;
      annee++;
    }
  }
}

/// Nombre d'échéances entièrement couvertes par les paiements : les
/// paiements couvrent les échéances dans l'ordre, la plus ancienne d'abord,
/// qu'ils soient faits avant ou après la date.
int _couvertes(Engagement g) =>
    g.montant.estPositif ? g.totalPaye.valeur ~/ g.montant.valeur : 0;

/// US-08 : statut payé / en retard de [g] le jour [aujourdhui].
StatutEcheances statutEcheances(Engagement g, Jour aujourdhui) {
  final couvertes = _couvertes(g);
  var arrivees = 0;
  var passees = 0;
  Jour? prochaine;
  var i = 0;
  for (final j in echeances(g)) {
    if (i == couvertes) prochaine = j;
    if (j > aujourdhui && i >= couvertes) break;
    if (j <= aujourdhui) arrivees++;
    if (j < aujourdhui) passees++;
    i++;
  }
  final du = Gnf(g.montant.valeur * arrivees) - g.totalPaye;
  final resteDu = du.estPositif ? du : Gnf.zero;
  final enRetard = passees > couvertes ? passees - couvertes : 0;
  final EtatEcheance etat;
  if (enRetard > 0) {
    etat = EtatEcheance.enRetard;
  } else if (arrivees > couvertes) {
    etat = EtatEcheance.aPayerAujourdhui;
  } else if (prochaine == null) {
    etat = EtatEcheance.termine;
  } else if (arrivees == 0 && couvertes == 0) {
    etat = EtatEcheance.aVenir;
  } else {
    etat = EtatEcheance.paye;
  }
  return StatutEcheances(
    etat: etat,
    prochaine: prochaine,
    resteDu: resteDu,
    echeancesEnRetard: enRetard,
  );
}

/// Rappel « échéance demain » à planifier le jour [jour] (US-08).
final class RappelEcheance {
  const RappelEcheance(this.engagement, this.echeance, this.montant);
  final String engagement;
  final Jour echeance;

  /// Reste à payer pour cette échéance (paiement partiel déduit).
  final Gnf montant;

  /// Jour du rappel : la veille de l'échéance.
  Jour get jour => echeance.ajouterJours(-1);

  /// Identifiant stable (replanification idempotente).
  String get cle => '$engagement|${echeance.iso}';
}

/// Rappels des échéances non couvertes dont la veille tombe entre
/// [aujourdhui] et [aujourdhui] + [horizonJours], dans l'ordre des jours.
/// Une échéance payée d'avance n'a pas de rappel ; une échéance déjà en
/// retard non plus (elle est signalée dans l'app).
List<RappelEcheance> rappelsEcheances(
  EtatFinances etat,
  Jour aujourdhui, {
  int horizonJours = 62,
}) {
  if (horizonJours < 0) {
    throw ArgumentError.value(horizonJours, 'horizonJours', 'positif');
  }
  final limite = aujourdhui.ajouterJours(horizonJours);
  final r = <RappelEcheance>[];
  for (final g in etat.engagements.values) {
    final couvertes = _couvertes(g);
    var i = 0;
    for (final j in echeances(g)) {
      final reste = i == couvertes
          ? g.montant - Gnf(g.totalPaye.valeur % g.montant.valeur)
          : g.montant;
      final rappel = RappelEcheance(g.id, j, reste);
      if (rappel.jour > limite) break;
      if (i >= couvertes && rappel.jour >= aujourdhui) r.add(rappel);
      i++;
    }
  }
  r.sort((a, b) {
    final c = a.jour.compareTo(b.jour);
    return c != 0 ? c : a.engagement.compareTo(b.engagement);
  });
  return r;
}
