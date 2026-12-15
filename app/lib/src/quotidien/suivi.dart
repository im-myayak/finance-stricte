import 'package:finance_domain/finance_domain.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../fournisseurs.dart';
import '../plateforme/rappels.dart';
import 'finances.dart';
import 'libelles.dart';

/// Heure du rappel la veille d'une échéance : 9 h, heure de Conakry (UTC).
const int heureRappel = 9;

/// iOS garde au plus 64 notifications en attente.
const int maxRappels = 60;

/// Identifiant stable d'un rappel (FNV-1a 32 bits ramené à 31 bits).
int idRappel(String cle) {
  var h = 0x811c9dc5;
  for (final o in cle.codeUnits) {
    h = ((h ^ o) * 0x01000193) & 0xffffffff;
  }
  return h & 0x7fffffff;
}

/// Rappels à planifier à [maintenant] : la veille de chaque échéance non
/// couverte des 62 prochains jours, à [heureRappel]. Nom et montant dans
/// le texte (choix de Yaya, ADR 0014).
List<RappelPlanifie> rappelsAPlanifier(EtatFinances e, DateTime maintenant) {
  final r = <RappelPlanifie>[];
  for (final x in rappelsEcheances(e, Jour.depuisInstant(maintenant))) {
    final quand = DateTime.utc(
      x.jour.annee,
      x.jour.mois,
      x.jour.jour,
      heureRappel,
    );
    if (!quand.isAfter(maintenant)) continue;
    final g = e.engagements[x.engagement]!;
    r.add(
      RappelPlanifie(
        id: idRappel(x.cle),
        quand: quand,
        titre: 'Échéance demain : ${g.nom}',
        corps: '${gnf(x.montant)} à payer le ${formaterJour(x.echeance)}.',
      ),
    );
    if (r.length == maxRappels) break;
  }
  return r;
}

/// Replanifie les rappels à chaque révision de la projection (paiement,
/// annulation, nouvel engagement…). Sans effet si l'appareil ne planifie
/// pas (navigateur).
Future<void> synchroniserRappels(
  PlanificateurRappels planificateur,
  EtatFinances? e,
  DateTime maintenant,
) async {
  if (e == null || !e.configure || !planificateur.disponible) return;
  try {
    await planificateur.remplacer(rappelsAPlanifier(e, maintenant));
  } on Object {
    // Planification refusée par le système : les échéances restent
    // signalées dans l'app (Accueil, Engagements).
  }
}

/// Branche [synchroniserRappels] sur la projection.
final synchroRappelsProvider = Provider<void>((ref) {
  ref.listen(
    etatFinancesProvider,
    (_, e) => synchroniserRappels(
      ref.read(planificateurRappelsProvider),
      e,
      ref.read(heureSystemeProvider).maintenant(),
    ),
    fireImmediately: true,
  );
});

/// Notifications autorisées (rafraîchi après une demande).
final rappelsAutorisesProvider = FutureProvider<bool>((ref) async {
  final p = ref.watch(planificateurRappelsProvider);
  return p.disponible && await p.autorise();
});

/// US-09 : bilans de toutes les périodes, recalculés depuis le journal à
/// chaque révision (rien n'est stocké à part).
final bilansProvider = FutureProvider<Bilans>((ref) async {
  ref.watch(revisionProvider);
  final moteur = await ref.watch(moteurProvider.future);
  return Bilans.calculer(await moteur.journal().toList());
});

String libelleStatut(StatutEcheances s) => switch (s.etat) {
  EtatEcheance.aVenir => 'Première échéance le ${formaterJour(s.prochaine!)}',
  EtatEcheance.aPayerAujourdhui => 'À payer aujourd’hui : ${gnf(s.resteDu)}',
  EtatEcheance.enRetard =>
    'En retard depuis le ${formaterJour(s.prochaine!)} : ${gnf(s.resteDu)}'
        '${s.echeancesEnRetard > 1 ? ' (${s.echeancesEnRetard} échéances)' : ''}',
  EtatEcheance.paye => 'Payé · prochaine le ${formaterJour(s.prochaine!)}',
  EtatEcheance.termine => 'Terminé',
};
