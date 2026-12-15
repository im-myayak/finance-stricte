import '../argent/gnf.dart';
import '../journal/entree_journal.dart';
import '../journal/registre_journal.dart';
import '../regles/evenements.dart';
import '../regles/modele.dart';
import '../regles/refus.dart';
import '../temps/jour.dart';

/// Déblocage R4 accordé, tel qu'inscrit au journal. Un déblocage n'efface
/// rien : il reste dans les rapports même si l'opération est annulée.
final class DeblocageTrace {
  const DeblocageTrace(this.jour, this.voie, this.motif, this.besoins);
  final Jour jour;
  final VoieDeblocage voie;
  final String motif;
  final List<Besoin> besoins;
}

/// US-09 : bilan d'une période de paie (le « mois » budgétaire, Q5).
/// Calculé à partir du journal seul : rien n'est stocké à part.
final class BilanPeriode {
  BilanPeriode._(this.debut);

  /// Premier jour de la période.
  final Jour debut;

  /// Premier jour de la période suivante ; `null` tant qu'elle est ouverte.
  Jour? fin;

  Gnf revenus = Gnf.zero;

  /// Dépenses courantes par identifiant de catégorie, frais compris (Q15).
  final Map<String, Gnf> depensesParCategorie = {};

  /// Dépenses liées aux engagements (Q14), hors plafonds.
  Gnf paiementsEngagements = Gnf.zero;

  /// Dépenses liées aux coffres (Q11).
  Gnf depensesSurCoffres = Gnf.zero;

  /// Entrées dans les coffres : part R1 des revenus, versements, disponible
  /// non dépensé versé à la clôture (Q4).
  Gnf epargne = Gnf.zero;

  /// Sorties de coffre par déblocage R4.
  Gnf deblocagesCoffres = Gnf.zero;

  final List<DeblocageTrace> deblocages = [];

  String get cle => debut.iso;

  Gnf get depensesCourantes =>
      depensesParCategorie.values.fold(Gnf.zero, (a, b) => a + b);

  Gnf get totalDepenses =>
      depensesCourantes + paiementsEngagements + depensesSurCoffres;

  /// Dépassements de plafond accordés (R2), dans l'ordre.
  List<DepassementPlafond> get depassements => [
    for (final d in deblocages) ...d.besoins.whereType<DepassementPlafond>(),
  ];

  void _ajouterCategorie(String categorie, Gnf m) {
    final v = (depensesParCategorie[categorie] ?? Gnf.zero) + m;
    if (v.estNul) {
      depensesParCategorie.remove(categorie);
    } else {
      depensesParCategorie[categorie] = v;
    }
  }
}

/// Bilans de toutes les périodes, de la plus ancienne à la plus récente.
final class Bilans {
  Bilans._(this.periodes);

  /// Rejoue [journal] (dans l'ordre) : opérations annulées exclues,
  /// déblocages conservés.
  factory Bilans.calculer(Iterable<EntreeJournal> journal) {
    final entrees = journal.toList();
    final annulees = <int>{
      for (final e in entrees)
        if (e.type == typeAnnulation) e.donnees[cleSequenceAnnulee]! as int,
    };
    final parCle = <String, BilanPeriode>{};
    final periodes = <BilanPeriode>[];
    BilanPeriode ouvrir(Jour debut) => parCle.putIfAbsent(debut.iso, () {
      final p = BilanPeriode._(debut);
      periodes.add(p);
      return p;
    });
    BilanPeriode de(Map<String, Object?> d) =>
        ouvrir(Jour.iso(d['periode']! as String));
    Gnf g(Map<String, Object?> d, String k) => Gnf((d[k] as int?) ?? 0);

    for (final e in entrees) {
      final d = e.donnees;
      if (annulees.contains(e.sequence)) continue;
      switch (e.type) {
        case Ev.configuration:
          ouvrir(
            PeriodeDePaie.contenant(
              Jour.iso(d['jour']! as String),
              d['jour_de_paie']! as int,
            ).debut,
          );
        case Ev.periodeCloturee:
          final p = de(d);
          final suivante = Jour.iso(d['suivante']! as String);
          p
            ..fin = suivante
            ..epargne += g(d, 'montant_verse');
          ouvrir(suivante);
        case Ev.revenu:
          final p = de(d)..revenus += g(d, 'montant');
          for (final a
              in (d['allocations']! as List<Object?>)
                  .cast<Map<String, Object?>>()) {
            if (a['cible'] == 'coffre') p.epargne += Gnf(a['montant']! as int);
          }
        case Ev.depense:
          final p = de(d);
          final m = g(d, 'montant');
          final frais = g(d, 'frais');
          switch (d['lien']) {
            case 'engagement':
              p.paiementsEngagements += m;
            case 'coffre':
              p.depensesSurCoffres += m;
            default:
              p._ajouterCategorie(d['categorie']! as String, m);
          }
          if (frais.estPositif) {
            p._ajouterCategorie(d['categorie_frais']! as String, frais);
          }
        case Ev.transfert:
          final frais = g(d, 'frais');
          if (frais.estPositif) {
            de(d)._ajouterCategorie(d['categorie_frais']! as String, frais);
          }
        case Ev.versementCoffre:
          de(d).epargne += g(d, 'montant');
        case Ev.deblocageCoffre:
          de(d).deblocagesCoffres += g(d, 'montant');
        case Ev.deblocageAccorde:
          final jour = Jour.depuisInstant(e.horodatage);
          // Période qui contient le jour du déblocage (la dernière ouverte
          // avant lui).
          BilanPeriode? p;
          for (final x in periodes) {
            if (x.debut <= jour) p = x;
          }
          if (p == null) break;
          p.deblocages.add(
            DeblocageTrace(
              jour,
              VoieDeblocage.values.byName(d['voie']! as String),
              d['motif']! as String,
              [
                for (final x
                    in (d['besoins']! as List<Object?>)
                        .cast<Map<String, Object?>>())
                  ?Besoin.depuisDonnees(x),
              ],
            ),
          );
      }
    }
    return Bilans._(List.unmodifiable(periodes));
  }

  final List<BilanPeriode> periodes;

  BilanPeriode? periode(String cle) {
    for (final p in periodes) {
      if (p.cle == cle) return p;
    }
    return null;
  }

  /// Les [n] périodes les plus récentes (graphiques sur 12 mois).
  List<BilanPeriode> derniers(int n) =>
      periodes.sublist(periodes.length > n ? periodes.length - n : 0);
}
