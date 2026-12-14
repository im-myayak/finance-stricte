import 'package:finance_domain/finance_domain.dart';

import '../widgets/dates.dart';

String gnf(Gnf m) => formaterGnf(m);

String libelleType(TypeCompte t) => switch (t) {
  TypeCompte.especes => 'Espèces',
  TypeCompte.banque => 'Banque',
  TypeCompte.mobileMoney => 'Mobile Money',
};

/// « 9 déc. 2026 ».
String formaterJour(Jour j) => '${j.jour} ${moisCourt[j.mois - 1]} ${j.annee}';

/// Période de paie : du début au dernier jour inclus.
String formaterPeriode(PeriodeDePaie p) =>
    'Du ${formaterJour(p.debut)} au ${formaterJour(p.fin.ajouterJours(-1))}';

String _nomCategorie(EtatFinances e, Object? id) =>
    e.categories[id]?.nom ?? 'catégorie';
String _nomCoffre(EtatFinances e, Object? id) => e.coffres[id]?.nom ?? 'coffre';

/// Ce que le déblocage autorise, en clair (R4).
String decrireBesoin(Besoin b, EtatFinances e) => switch (b) {
  DepassementPlafond(:final categorie, :final plafond, :final totalApres) =>
    'Dépassement du plafond « ${_nomCategorie(e, categorie)} » : '
        '${gnf(totalApres)} pour un plafond de ${gnf(plafond)}.',
  DisponibleInsuffisant(:final manque) =>
    'Disponible insuffisant : il manque ${gnf(manque)}.',
  RetraitCoffre(:final coffre, :final montant) =>
    'Sortie de ${gnf(montant)} du coffre verrouillé « '
        '${_nomCoffre(e, coffre)} ».',
  HaussePlafondImmediate(:final categorie, :final nouveau) =>
    'Hausse immédiate du plafond « ${_nomCategorie(e, categorie)} » à '
        '${gnf(nouveau)}.',
  AssouplissementCoffre(:final coffre) =>
    'Assouplissement du coffre « ${_nomCoffre(e, coffre)} ».',
  AnnulationProtegee() => 'Annulation d’une opération protégée.',
  RemplacementSansAncienne() =>
    'Remplacement de la personne de confiance sans son accord.',
};

/// Libellé d'une entrée du journal (R5), sans rien recalculer.
String decrireEntree(EntreeJournal e, EtatFinances etat) {
  final d = e.donnees;
  Gnf g(String k) => Gnf((d[k] as int?) ?? 0);
  String compte(Object? id) => etat.comptes[id]?.nom ?? 'compte';
  return switch (e.type) {
    Ev.configuration =>
      'Premiers réglages : paie le ${d['jour_de_paie']}, '
          'épargne minimale ${d['minimum_epargne_pct']} %',
    Ev.jourDePaieModifie => 'Jour de paie changé : le ${d['jour_de_paie']}',
    Ev.minimumEpargne =>
      'Épargne minimale : ${d['pourcentage']} % à partir du '
          '${formaterJour(Jour.iso(d['effet']! as String))}',
    Ev.coffreFinDePeriode =>
      'Coffre de fin de période : ${_nomCoffre(etat, d['coffre'])}',
    Ev.compteOuvert =>
      'Compte ouvert : ${d['nom']} (${gnf(g('solde_initial'))})',
    Ev.compteRenomme => 'Compte renommé : ${d['nom']}',
    Ev.compteArchive => 'Compte archivé : ${compte(d['id'])}',
    Ev.categorieCreee =>
      'Catégorie créée : ${d['nom']}, plafond ${gnf(g('plafond'))}',
    Ev.plafondModifie =>
      'Plafond « ${_nomCategorie(etat, d['id'])} » : ${gnf(g('plafond'))} '
          'à partir du ${formaterJour(Jour.iso(d['effet']! as String))}',
    Ev.categorieArchivee =>
      'Catégorie archivée : ${_nomCategorie(etat, d['id'])}',
    Ev.engagementCree =>
      'Engagement créé : ${d['nom']}, ${gnf(g('montant'))} le '
          '${d['jour_du_mois']}',
    Ev.engagementArrete =>
      'Engagement arrêté : ${etat.engagements[d['id']]?.nom ?? ''}',
    Ev.coffreCree =>
      'Coffre créé : ${d['nom']}, objectif ${gnf(g('objectif'))}',
    Ev.coffreModifie => 'Coffre modifié : ${_nomCoffre(etat, d['id'])}',
    Ev.coffreProlonge => 'Coffre prolongé : ${_nomCoffre(etat, d['id'])}',
    Ev.coffreLibere => 'Coffre libéré : ${_nomCoffre(etat, d['id'])}',
    Ev.revenu =>
      '${d['nature'] == 'salaire' ? 'Salaire' : 'Revenu'} '
          '${gnf(g('montant'))} sur ${compte(d['compte'])}',
    Ev.depense => _depense(d, etat, g),
    Ev.transfert =>
      'Transfert ${gnf(g('montant'))} : ${compte(d['source'])} → '
          '${compte(d['destination'])}'
          '${g('frais').estPositif ? ', frais ${gnf(g('frais'))}' : ''}',
    Ev.versementCoffre =>
      'Versement ${gnf(g('montant'))} dans ${_nomCoffre(etat, d['coffre'])}',
    Ev.deblocageCoffre =>
      'Sortie de ${gnf(g('montant'))} du coffre '
          '${_nomCoffre(etat, d['coffre'])}',
    Ev.deblocageAccorde =>
      'Déblocage (${d['voie'] == 'urgence' ? 'urgence' : 'personne de '
                'confiance'}) : ${d['motif']}',
    Ev.periodeCloturee =>
      'Période clôturée, ${gnf(g('montant_verse'))} versés au coffre',
    Ev.confianceDesignee => 'Personne de confiance : ${d['nom']}',
    Ev.pinReinitialise => 'Code d’accès réinitialisé',
    Ev.sauvegardeRestauree => 'Sauvegarde restaurée',
    typeAnnulation =>
      'Annulation de l’opération n° ${d[cleSequenceAnnulee]} : '
          '${d['motif']}',
    _ => e.type,
  };
}

String _depense(
  Map<String, Object?> d,
  EtatFinances etat,
  Gnf Function(String) g,
) {
  final cible = switch (d['lien']) {
    'engagement' => etat.engagements[d['lien_id']]?.nom ?? 'engagement',
    'coffre' => _nomCoffre(etat, d['lien_id']),
    _ => _nomCategorie(etat, d['categorie']),
  };
  final frais = g('frais').estPositif ? ' + frais ${gnf(g('frais'))}' : '';
  final note = (d['note'] as String?)?.trim() ?? '';
  return 'Dépense ${gnf(g('montant'))}$frais : $cible'
      '${note.isEmpty ? '' : ' ($note)'}';
}
