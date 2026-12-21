import '../argent/gnf.dart';

/// Motif d'un refus de commande. Les libellés ne contiennent aucun montant.
enum CodeRefus {
  configurationAbsente('Configurez d’abord le jour de paie.'),
  configurationDejaFaite('La configuration initiale est déjà faite.'),
  identifiantDejaUtilise('Cet identifiant existe déjà.'),
  nomVide('Le nom est obligatoire.'),
  montantInvalide('Montant invalide.'),
  pourcentageInvalide('Pourcentage invalide.'),
  jourInvalide('Jour invalide.'),
  dateFuture('La date ne peut pas être dans le futur.'),
  periodeCloturee('Cette période de paie est clôturée.'),
  compteInconnu('Compte inconnu.'),
  compteArchive('Ce compte est archivé.'),
  memeCompte('Les comptes source et destination sont identiques.'),
  soldeInsuffisant('Solde du compte insuffisant (espèces et Mobile Money).'),
  categorieInconnue('Catégorie inconnue.'),
  categorieArchivee('Cette catégorie est archivée.'),
  categorieFraisAbsente('Créez d’abord la catégorie Frais.'),
  categorieFraisExistante('La catégorie Frais existe déjà.'),
  categorieInterdite(
    'Une dépense liée à un engagement ou un coffre est hors catégorie.',
  ),
  categorieObligatoire('La catégorie est obligatoire.'),
  engagementInconnu('Engagement inconnu.'),
  coffreInconnu('Coffre inconnu.'),
  coffreATerme(
    'Ce coffre est à terme : son argent ne sort que par une dépense liée.',
  ),
  coffreFinDePeriodeAbsent('Choisissez le coffre de fin de période.'),
  echeanceInvalide('Échéance invalide.'),
  echeanceNonAtteinte('L’échéance du coffre n’est pas atteinte.'),
  objectifAtteint('L’objectif du coffre est atteint.'),
  repartitionInvalide('Répartition vers les coffres invalide.'),
  epargneMinimaleNonRespectee(
    'La part minimale d’épargne n’est pas respectée.',
  ),
  disponibleInsuffisant('Disponible insuffisant.'),
  operationInconnue('Opération inconnue.'),
  operationNonAnnulable('Cette opération ne peut pas être annulée.'),
  operationDejaAnnulee('Cette opération est déjà annulée.'),
  annulationImpossible('Annulation impossible : l’argent a déjà été utilisé.'),
  motifObligatoire('Le motif est obligatoire.'),
  horlogeNonFiable(
    'L’heure du téléphone est suspecte : déblocages et échéances bloqués.',
  ),
  aucunePersonneDeConfiance('Aucune personne de confiance active.'),
  personneDeConfianceDejaDesignee(
    'Une personne de confiance est déjà désignée.',
  ),
  remplacementEnCours(
    'Un remplacement de personne de confiance est déjà en cours.',
  ),
  codeInvalide('Code de la personne de confiance invalide ou déjà utilisé.'),
  quotaUrgenceEpuise('Urgence déjà utilisée ce trimestre.'),
  urgenceIndisponible(
    'Pas d’urgence sur la version web : passez par la personne de confiance.',
  ),
  appareilCompromis(
    'Téléphone rooté ou jailbreaké : les déblocages sont refusés.',
  ),
  urgenceAppareilCompromis(
    'Téléphone rooté ou jailbreaké : pas d’urgence, '
    'passez par la personne de confiance.',
  ),
  urgenceInsuffisante(
    'Au-delà de la limite d’une urgence : passez par la personne de confiance.',
  );

  const CodeRefus(this.libelle);
  final String libelle;
}

/// Commande refusée.
final class Refus {
  const Refus(this.code);
  final CodeRefus code;

  @override
  bool operator ==(Object other) => other is Refus && other.code == code;

  @override
  int get hashCode => code.hashCode;

  @override
  String toString() => 'Refus(${code.name})';
}

/// Ce qu'une commande demande de débloquer (R2, R3, R4). Chaque besoin dit
/// si la voie d'urgence suffit (limites Q10) ; sinon, seule la personne de
/// confiance peut débloquer.
sealed class Besoin {
  const Besoin();

  /// Relit la forme journal ([versDonnees]) ; `null` si le type est inconnu
  /// (entrée écrite par une version plus récente).
  static Besoin? depuisDonnees(Map<String, Object?> d) {
    Gnf g(String k) => Gnf(d[k]! as int);
    String s(String k) => d[k]! as String;
    return switch (d['type']) {
      'depassement_plafond' => DepassementPlafond(
        s('categorie'),
        g('plafond'),
        g('total_apres'),
      ),
      'disponible_insuffisant' => DisponibleInsuffisant(g('manque')),
      'retrait_coffre' => RetraitCoffre(s('coffre'), g('montant'), g('solde')),
      'hausse_plafond' => HaussePlafondImmediate(
        s('categorie'),
        g('ancien'),
        g('nouveau'),
      ),
      'assouplissement_coffre' => AssouplissementCoffre(s('coffre')),
      'annulation_protegee' => AnnulationProtegee(d['sequence']! as int),
      'remplacement_sans_ancienne' => const RemplacementSansAncienne(),
      _ => null,
    };
  }

  bool get urgencePossible;

  /// Forme journal (aucune donnée sensible au-delà des montants concernés).
  Map<String, Object?> versDonnees();
}

/// R2 : la dépense porterait la catégorie au-delà de son plafond.
/// Urgence possible jusqu'à plafond + 25 % (Q10).
final class DepassementPlafond extends Besoin {
  const DepassementPlafond(this.categorie, this.plafond, this.totalApres);
  final String categorie;
  final Gnf plafond;
  final Gnf totalApres;

  @override
  bool get urgencePossible =>
      totalApres <=
      plafond + plafond.pourcentage(25, arrondi: Arrondi.versLeBas);

  @override
  Map<String, Object?> versDonnees() => {
    'type': 'depassement_plafond',
    'categorie': categorie,
    'plafond': plafond.valeur,
    'total_apres': totalApres.valeur,
  };
}

/// R2 : le disponible deviendrait négatif. Personne de confiance seulement
/// (Q10 ne prévoit pas d'urgence pour ce cas ; voir les questions du lot 2).
final class DisponibleInsuffisant extends Besoin {
  const DisponibleInsuffisant(this.manque);
  final Gnf manque;

  @override
  bool get urgencePossible => false;

  @override
  Map<String, Object?> versDonnees() => {
    'type': 'disponible_insuffisant',
    'manque': manque.valeur,
  };
}

/// R3 : sortie d'argent d'un coffre verrouillé. Urgence possible jusqu'à
/// 25 % du solde du coffre (Q10).
final class RetraitCoffre extends Besoin {
  const RetraitCoffre(this.coffre, this.montant, this.solde);
  final String coffre;
  final Gnf montant;
  final Gnf solde;

  @override
  bool get urgencePossible =>
      montant <= solde.pourcentage(25, arrondi: Arrondi.versLeBas);

  @override
  Map<String, Object?> versDonnees() => {
    'type': 'retrait_coffre',
    'coffre': coffre,
    'montant': montant.valeur,
    'solde': solde.valeur,
  };
}

/// Q6 : hausse de plafond effective tout de suite. Urgence possible jusqu'à
/// +25 % (même limite que le dépassement, Q10).
final class HaussePlafondImmediate extends Besoin {
  const HaussePlafondImmediate(this.categorie, this.ancien, this.nouveau);
  final String categorie;
  final Gnf ancien;
  final Gnf nouveau;

  @override
  bool get urgencePossible =>
      nouveau <= ancien + ancien.pourcentage(25, arrondi: Arrondi.versLeBas);

  @override
  Map<String, Object?> versDonnees() => {
    'type': 'hausse_plafond',
    'categorie': categorie,
    'ancien': ancien.valeur,
    'nouveau': nouveau.valeur,
  };
}

/// Q7 : modification moins stricte d'un coffre. Personne de confiance
/// seulement (une échéance avancée ou un objectif baissé libérerait tout).
final class AssouplissementCoffre extends Besoin {
  const AssouplissementCoffre(this.coffre);
  final String coffre;

  @override
  bool get urgencePossible => false;

  @override
  Map<String, Object?> versDonnees() => {
    'type': 'assouplissement_coffre',
    'coffre': coffre,
  };
}

/// Q8 : annulation d'un revenu, d'un versement de coffre, ou d'une dépense
/// ou d'un transfert après 24 h. Les retraits de coffre qu'elle entraîne
/// sont des besoins distincts, avec leurs propres limites.
final class AnnulationProtegee extends Besoin {
  const AnnulationProtegee(this.sequence);
  final int sequence;

  @override
  bool get urgencePossible => true;

  @override
  Map<String, Object?> versDonnees() => {
    'type': 'annulation_protegee',
    'sequence': sequence,
  };
}

/// Q13 : remplacement de la personne de confiance sans l'ancienne.
final class RemplacementSansAncienne extends Besoin {
  const RemplacementSansAncienne();

  @override
  bool get urgencePossible => true;

  @override
  Map<String, Object?> versDonnees() => {'type': 'remplacement_sans_ancienne'};
}
