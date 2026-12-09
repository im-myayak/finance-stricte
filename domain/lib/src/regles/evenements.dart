/// Types d'événements inscrits au journal par le moteur de règles.
///
/// Les données sont des `Map` sérialisées en JSON canonique : montants en
/// entiers GNF, dates en `AAAA-MM-JJ`. Les montants calculés (répartition R1,
/// part prise sur une réserve…) sont inscrits tels quels : rejouer le journal
/// ne recalcule rien, même si les règles évoluent.
abstract final class Ev {
  static const configuration = 'configuration_initialisee';
  static const jourDePaieModifie = 'jour_de_paie_modifie';
  static const minimumEpargne = 'minimum_epargne_modifie';
  static const coffreFinDePeriode = 'coffre_fin_de_periode_choisi';
  static const compteOuvert = 'compte_ouvert';
  static const compteRenomme = 'compte_renomme';
  static const compteArchive = 'compte_archive';
  static const categorieCreee = 'categorie_creee';
  static const plafondModifie = 'plafond_modifie';
  static const categorieArchivee = 'categorie_archivee';
  static const engagementCree = 'engagement_cree';
  static const engagementArrete = 'engagement_arrete';
  static const coffreCree = 'coffre_cree';
  static const coffreModifie = 'coffre_modifie';
  static const coffreProlonge = 'coffre_prolonge';
  static const coffreLibere = 'coffre_libere';
  static const revenu = 'revenu_saisi';
  static const depense = 'depense_saisie';
  static const transfert = 'transfert_effectue';
  static const versementCoffre = 'versement_coffre';
  static const deblocageCoffre = 'deblocage_coffre';
  static const deblocageAccorde = 'deblocage_accorde';
  static const periodeCloturee = 'periode_cloturee';
  static const confianceDesignee = 'personne_de_confiance_designee';
  static const pinReinitialise = 'pin_reinitialise';
  static const sauvegardeRestauree = 'sauvegarde_restauree';

  /// Opérations annulables (Q8). Les autres se corrigent par une nouvelle
  /// commande (ex. modifier un plafond), jamais par une annulation.
  static const annulables = {revenu, depense, transfert, versementCoffre};
}
