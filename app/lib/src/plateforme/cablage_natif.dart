import 'dart:io';

import 'package:finance_data/finance_data.dart';
import 'package:finance_domain/finance_domain.dart';
import 'package:path_provider/path_provider.dart';

import '../coffre_cles_securise.dart';
import 'coffre_biometrique.dart';
import 'fichier_plantages.dart';
import 'rappels.dart';
import 'rappels_natifs.dart';

/// Téléphone : la voie d'urgence est ouverte (le Keystore / Keychain
/// protège le quota, Q17).
const bool urgenceAutorisee = true;

/// Téléphone : sur le web, un bandeau rappelle les limites du navigateur.
const bool surLeWeb = false;

CoffreCles creerCoffreCles() => CoffreClesSecurise();

CoffreBiometrique creerCoffreBiometrique() => CoffreBiometriquePlateforme();

HeureReseau creerHeureReseau() => HeureReseauHttps();

Future<EmplacementBase> creerEmplacementBase(CoffreCles coffre) async {
  final dossier = await getApplicationSupportDirectory();
  return EmplacementFichier(File('${dossier.path}/finance.db'));
}

PlanificateurRappels creerPlanificateurRappels() => RappelsNatifs();

/// Q22 : journal des plantages dans le bac à sable de l'app (exclu des
/// sauvegardes Android par data_extraction_rules, et d'iCloud ci-dessous).
FichierTexte creerFichierPlantages() => FichierPlantages();
