/// Q21 : détection root / jailbreak, sans MAS-R complet en V1.
///
/// La sonde est native (Android, iOS) et contournable par un attaquant
/// déterminé : elle ferme les déblocages R4 qu'un téléphone compromis rend
/// triviaux à forger, elle ne prétend pas protéger le reste.
library;

/// Ce qu'un téléphone rooté ou jailbreaké ferme parmi les déblocages R4.
enum PolitiqueAppareilCompromis {
  /// Tout reste possible ; le déblocage est marqué au journal.
  avertir,

  /// Urgence (et remplacement Q13) refusée ; personne de confiance permise,
  /// marquée au journal.
  bloquerUrgence,

  /// Aucun déblocage R4.
  bloquerTout,
}

/// Indices relevés par la sonde. Aucun ne contient de donnée personnelle.
enum IndiceCompromission {
  binaireSu,
  applicationRoot,
  systemeModifiable,
  cleDeTest,
  outilInjection,
  jailbreak,
  ecritureHorsBacASable,
  erreurSonde,
}

/// Port : état d'intégrité du téléphone.
abstract interface class SondeIntegrite {
  /// Indices relevés ; vide si rien de suspect.
  Future<Set<IndiceCompromission>> indices();
}

/// Web et tests : rien à sonder.
final class SondeIntegriteNeutre implements SondeIntegrite {
  const SondeIntegriteNeutre();

  @override
  Future<Set<IndiceCompromission>> indices() async => const {};
}
