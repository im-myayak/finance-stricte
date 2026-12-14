import 'dart:io';

import 'package:finance_data/finance_data.dart';
import 'package:finance_domain/finance_domain.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import 'coffre_cles_securise.dart';
import 'plateforme/coffre_biometrique.dart';
import 'plateforme/fichiers.dart';
import 'plateforme/securite_plateforme.dart';

final coffreClesProvider = Provider<CoffreCles>((ref) => CoffreClesSecurise());

final coffreBiometriqueProvider = Provider<CoffreBiometrique>(
  (ref) => CoffreBiometriquePlateforme(),
);

final securitePlateformeProvider = Provider<SecuritePlateforme>(
  (ref) => const SecuritePlateformeNative(),
);

final selecteurFichiersProvider = Provider<SelecteurFichiers>(
  (ref) => const SelecteurFichiersSysteme(),
);

final deriveurPinProvider = Provider<DeriveurPin>(
  (ref) => const DeriveurPinArgon2id(),
);

final heureSystemeProvider = Provider<HeureSysteme>(
  (ref) => const HeureSystemeLocale(),
);

final heureReseauProvider = Provider<HeureReseau>((ref) => HeureReseauHttps());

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

/// Fichier de la base chiffrée.
final fichierBaseProvider = FutureProvider<File>((ref) async {
  final dossier = await getApplicationSupportDirectory();
  return File('${dossier.path}/finance.db');
});

/// Base chiffrée, ouverte une seule fois pour toute l'application.
///
/// Pas de nouvelle tentative automatique (Riverpod 3 réessaie par défaut) :
/// une clé refusée ou un chiffrement absent ne se corrige pas en réessayant.
final baseFinanceProvider = FutureProvider<BaseFinance>(retry: _jamais, (
  ref,
) async {
  final coffre = ref.watch(coffreClesProvider);
  final fichier = await ref.watch(fichierBaseProvider.future);
  // Termine une restauration interrompue avant toute ouverture.
  await ServiceSauvegarde.finaliserRestauration(
    fichierBase: fichier,
    coffre: coffre,
  );
  final cle = await GestionnaireCleBase(coffre).obtenirOuCreer();
  final base = BaseFinance(ouvrirBaseChiffree(fichier, cle));
  ref.onDispose(base.close);
  // Force la création du fichier, puis l'exclut de la sauvegarde iCloud.
  await base.customSelect('SELECT 1').get();
  await ref.read(securitePlateformeProvider).exclureDeLaSauvegarde(fichier);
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
  );
  await moteur.ouvrir();
  return moteur;
});

Duration? _jamais(int tentative, Object erreur) => null;
