import 'package:finance_data/finance_data.dart';
import 'package:finance_domain/finance_domain.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'plateforme/cablage.dart' as plateforme;
import 'plateforme/fichiers.dart';
import 'plateforme/rappels.dart';
import 'plateforme/securite_plateforme.dart';

final coffreClesProvider = Provider<CoffreCles>(
  (ref) => plateforme.creerCoffreCles(),
);

final coffreBiometriqueProvider = Provider<CoffreBiometrique>(
  (ref) => plateforme.creerCoffreBiometrique(),
);

final securitePlateformeProvider = Provider<SecuritePlateforme>(
  (ref) => const SecuritePlateformeNative(),
);

final selecteurFichiersProvider = Provider<SelecteurFichiers>(
  (ref) => const SelecteurFichiersSysteme(),
);

final planificateurRappelsProvider = Provider<PlanificateurRappels>(
  (ref) => plateforme.creerPlanificateurRappels(),
);

final deriveurPinProvider = Provider<DeriveurPin>(
  (ref) => const DeriveurPinArgon2id(),
);

final heureSystemeProvider = Provider<HeureSysteme>(
  (ref) => const HeureSystemeLocale(),
);

final heureReseauProvider = Provider<HeureReseau>(
  (ref) => plateforme.creerHeureReseau(),
);

/// Horloge de confiance : 10 min d'écart réseau, 5 s de recul (validé par
/// Yaya, ADR 0009 point 9).
final horlogeProvider = Provider<HorlogeDeConfiance>(
  (ref) => HorlogeDeConfiance(
    systeme: ref.watch(heureSystemeProvider),
    reseau: ref.watch(heureReseauProvider),
    stockage: ref.watch(coffreClesProvider),
    ecartTolere: const Duration(minutes: 10),
    toleranceRecul: const Duration(seconds: 5),
  ),
);

final serviceAccesProvider = Provider<ServiceAcces>(
  (ref) => ServiceAcces(
    stockage: ref.watch(coffreClesProvider),
    horloge: ref.watch(horlogeProvider),
    deriveur: ref.watch(deriveurPinProvider),
    biometrie: ref.watch(coffreBiometriqueProvider),
  ),
);

final serviceSauvegardeProvider = Provider<ServiceSauvegarde>(
  (ref) => ServiceSauvegarde(),
);

/// Emplacement de la base chiffrée : fichier (téléphone) ou IndexedDB
/// (navigateur, ADR 0012).
final emplacementBaseProvider = FutureProvider<EmplacementBase>(
  (ref) => plateforme.creerEmplacementBase(ref.watch(coffreClesProvider)),
);

/// Faux sur le web (ADR 0012) : seule la personne de confiance débloque.
final urgenceAutoriseeProvider = Provider<bool>(
  (ref) => plateforme.urgenceAutorisee,
);

/// Q22 : journal local des plantages, sans montants (remplacé dans main).
final journalPlantagesProvider = Provider<JournalPlantages>(
  (ref) => JournalPlantages(FichierTexteEnMemoire()),
);

/// Q21 : sonde root / jailbreak.
final sondeIntegriteProvider = Provider<SondeIntegrite>(
  (ref) => const SondeIntegriteNative(),
);

/// Q21 : ce qu'un téléphone rooté ou jailbreaké ferme parmi les
/// déblocages R4 (ADR 0015).
final politiqueAppareilProvider = Provider<PolitiqueAppareilCompromis>(
  (ref) => PolitiqueAppareilCompromis.bloquerUrgence,
);

/// Base chiffrée, ouverte une seule fois pour toute l'application.
///
/// Pas de nouvelle tentative automatique (Riverpod 3 réessaie par défaut) :
/// une clé refusée ou un chiffrement absent ne se corrige pas en réessayant.
final baseFinanceProvider = FutureProvider<BaseFinance>(retry: _jamais, (
  ref,
) async {
  final coffre = ref.watch(coffreClesProvider);
  final emplacement = await ref.watch(emplacementBaseProvider.future);
  // Termine une restauration interrompue avant toute ouverture.
  await ServiceSauvegarde.finaliserRestauration(
    emplacement: emplacement,
    coffre: coffre,
  );
  final cle = await GestionnaireCleBase(coffre).obtenirOuCreer();
  final base = BaseFinance(emplacement.ouvrir(cle));
  ref.onDispose(base.close);
  // Force la création du fichier, puis l'exclut de la sauvegarde iCloud.
  await base.customSelect('SELECT 1').get();
  await ref
      .read(securitePlateformeProvider)
      .exclureDeLaSauvegarde(emplacement.chemin);
  return base;
});

/// Moteur de règles sur le journal de la base, clé HMAC du coffre.
/// Lève [JournalCorrompu] si le journal a été altéré ou tronqué.
final moteurProvider = FutureProvider<MoteurRegles>(retry: _jamais, (
  ref,
) async {
  final base = await ref.watch(baseFinanceProvider.future);
  final coffre = ref.watch(coffreClesProvider);
  final moteur = MoteurRegles(
    registre: RegistreJournal(
      StockageJournalDrift(base),
      await GestionnaireCleJournal(coffre).signataire(),
    ),
    horloge: ref.watch(horlogeProvider),
    verificateur: VerificateurTotp(coffre),
    stockage: coffre,
    urgenceAutorisee: ref.watch(urgenceAutoriseeProvider),
    sondeIntegrite: ref.watch(sondeIntegriteProvider),
    politiqueAppareil: ref.watch(politiqueAppareilProvider),
  );
  await moteur.ouvrir();
  return moteur;
});

Duration? _jamais(int tentative, Object erreur) => null;
