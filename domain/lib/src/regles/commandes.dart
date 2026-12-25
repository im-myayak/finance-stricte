import '../argent/gnf.dart';
import '../temps/jour.dart';
import 'modele.dart';

/// Commande envoyée par l'interface au moteur de règles.
sealed class Commande {
  const Commande();
}

final class Configurer extends Commande {
  const Configurer({required this.jourDePaie, required this.minimumEpargnePct});
  final int jourDePaie;

  /// Q3 bis : part minimale des revenus hors salaire versée en coffre.
  final int minimumEpargnePct;
}

/// Changement du jour de paie : sans approbation, effet à la fin de la
/// période en cours (la période en cours n'est jamais raccourcie).
final class ModifierJourDePaie extends Commande {
  const ModifierJourDePaie(this.jourDePaie);
  final int jourDePaie;
}

final class ChoisirCoffreFinDePeriode extends Commande {
  const ChoisirCoffreFinDePeriode(this.coffre);
  final String coffre;
}

final class ModifierMinimumEpargne extends Commande {
  const ModifierMinimumEpargne(this.pourcentage);
  final int pourcentage;
}

final class OuvrirCompte extends Commande {
  const OuvrirCompte({
    required this.id,
    required this.nom,
    required this.type,
    required this.soldeInitial,
    this.operateur,
  });
  final String id;
  final String nom;
  final TypeCompte type;
  final Gnf soldeInitial;
  final String? operateur;
}

final class RenommerCompte extends Commande {
  const RenommerCompte(this.id, this.nom);
  final String id;
  final String nom;
}

final class ArchiverCompte extends Commande {
  const ArchiverCompte(this.id);
  final String id;
}

final class CreerCategorie extends Commande {
  const CreerCategorie({
    required this.id,
    required this.nom,
    required this.plafond,
    this.frais = false,
  });
  final String id;
  final String nom;
  final Gnf plafond;

  /// Q15 : catégorie des frais de transfert (une seule).
  final bool frais;
}

final class ModifierPlafond extends Commande {
  const ModifierPlafond(this.categorie, this.plafond, {this.immediat = false});
  final String categorie;
  final Gnf plafond;

  /// Hausse effective tout de suite (passe par R4) plutôt qu'à la période
  /// suivante (Q6). Sans effet sur une baisse, toujours immédiate.
  final bool immediat;
}

final class ArchiverCategorie extends Commande {
  const ArchiverCategorie(this.id);
  final String id;
}

final class CreerEngagement extends Commande {
  const CreerEngagement({
    required this.id,
    required this.nom,
    required this.montant,
    required this.jourDuMois,
    required this.compte,
  });
  final String id;
  final String nom;
  final Gnf montant;
  final int jourDuMois;
  final String compte;
}

final class ArreterEngagement extends Commande {
  const ArreterEngagement(this.id);
  final String id;
}

final class CreerCoffre extends Commande {
  const CreerCoffre({
    required this.id,
    required this.nom,
    required this.objectif,
    required this.echeance,
    required this.versementMensuel,
  });
  final String id;
  final String nom;
  final Gnf objectif;
  final Jour echeance;
  final Gnf versementMensuel;
}

final class ModifierCoffre extends Commande {
  const ModifierCoffre({
    required this.id,
    required this.objectif,
    required this.echeance,
    required this.versementMensuel,
  });
  final String id;
  final Gnf objectif;
  final Jour echeance;
  final Gnf versementMensuel;
}

/// Q11 : échéance passée sans objectif atteint, l'utilisateur prolonge…
final class ProlongerCoffre extends Commande {
  const ProlongerCoffre(this.id, this.echeance);
  final String id;
  final Jour echeance;
}

/// … ou libère : le coffre passe à terme.
final class LibererCoffre extends Commande {
  const LibererCoffre(this.id);
  final String id;
}

final class SaisirRevenu extends Commande {
  const SaisirRevenu({
    required this.id,
    required this.compte,
    required this.montant,
    required this.jour,
    required this.nature,
    this.repartition = const {},
    this.note,
  });
  final String id;
  final String compte;
  final Gnf montant;
  final Jour jour;
  final NatureRevenu nature;

  /// Revenu hors salaire (Q1/Q3) : pourcentage du reste par coffre.
  final Map<String, int> repartition;
  final String? note;
}

final class SaisirDepense extends Commande {
  const SaisirDepense({
    required this.id,
    required this.compte,
    required this.montant,
    required this.jour,
    this.categorie,
    this.lien,
    this.note,
    this.frais = Gnf.zero,
  });
  final String id;
  final String compte;
  final Gnf montant;
  final Jour jour;

  /// Frais de l'opérateur (modèles Mobile Money, US-04) : dépense dans la
  /// catégorie Frais (Q15), prélevée sur le même compte et le disponible.
  final Gnf frais;

  /// Obligatoire pour une dépense courante, interdite si [lien] est donné.
  final String? categorie;

  /// Paiement d'un engagement (Q14) ou dépense d'un coffre (Q11).
  final LienDepense? lien;
  final String? note;
}

final class Transferer extends Commande {
  const Transferer({
    required this.id,
    required this.source,
    required this.destination,
    required this.montant,
    required this.jour,
    this.frais = Gnf.zero,
  });
  final String id;
  final String source;
  final String destination;
  final Gnf montant;
  final Jour jour;

  /// Q15 : dépense dans la catégorie Frais, prélevée sur le compte source.
  final Gnf frais;
}

final class VerserDansCoffre extends Commande {
  const VerserDansCoffre({
    required this.id,
    required this.coffre,
    required this.montant,
  });
  final String id;
  final String coffre;
  final Gnf montant;
}

/// US-07 : sortir de l'argent d'un coffre verrouillé vers le disponible.
final class DebloquerCoffre extends Commande {
  const DebloquerCoffre({
    required this.id,
    required this.coffre,
    required this.montant,
  });
  final String id;
  final String coffre;
  final Gnf montant;
}

final class Annuler extends Commande {
  const Annuler(this.sequence, this.motif);
  final int sequence;
  final String motif;
}

final class DesignerPersonneDeConfiance extends Commande {
  const DesignerPersonneDeConfiance({
    required this.id,
    required this.nom,
    required this.code,
  });
  final String id;
  final String nom;

  /// Premier code, qui prouve que l'enrôlement TOTP a réussi.
  final String code;
}

final class RemplacerPersonneDeConfiance extends Commande {
  const RemplacerPersonneDeConfiance({
    required this.id,
    required this.nom,
    required this.codeNouvelle,
    this.codeAncienne,
    this.motif = '',
  });
  final String id;
  final String nom;
  final String codeNouvelle;

  /// Avec : effet à 7 jours (CDC). Sans : urgence du trimestre consommée et
  /// effet à 30 jours (Q13), motif obligatoire.
  final String? codeAncienne;
  final String motif;
}

/// PIN oublié (Q16) : le code TOTP de la personne de confiance active
/// autorise la définition d'un nouveau PIN. Usage unique, journalisé.
final class ReinitialiserPin extends Commande {
  const ReinitialiserPin(this.code);
  final String code;
}

/// Trace d'une restauration de sauvegarde (R5), inscrite juste après la
/// restauration : date de la sauvegarde et dernière séquence restaurée.
final class ConsignerRestauration extends Commande {
  const ConsignerRestauration({
    required this.sauvegardeDu,
    required this.derniereSequence,
  });
  final DateTime sauvegardeDu;
  final int derniereSequence;
}

/// Voie de déblocage fournie par l'utilisateur (R4).
sealed class Deblocage {
  const Deblocage(this.motif);
  final String motif;
}

final class DeblocageConfiance extends Deblocage {
  const DeblocageConfiance({required String motif, required this.code})
    : super(motif);
  final String code;
}

final class DeblocageUrgence extends Deblocage {
  const DeblocageUrgence({required String motif}) : super(motif);
}
