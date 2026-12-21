import 'dart:js_interop';

import 'package:finance_data/finance_data.dart';
import 'package:finance_data/web.dart';
import 'package:finance_domain/finance_domain.dart';
import 'package:web/web.dart' as web;

import 'rappels.dart';
import 'web/coffre_cles_navigateur.dart';

/// Navigateur (ADR 0012) : rien n'empêche de revenir à une ancienne copie
/// des données du site, donc de remettre le quota d'urgence à zéro. La voie
/// d'urgence est fermée ; seule la personne de confiance débloque.
const bool urgenceAutorisee = false;

const bool surLeWeb = true;

CoffreCles creerCoffreCles() => CoffreClesNavigateur();

/// Q22 : pas de fichier dans le navigateur ; le journal des plantages vit
/// le temps de l'onglet.
FichierTexte creerFichierPlantages() => FichierTexteEnMemoire();

/// Pas de notification planifiée dans le navigateur (ADR 0014).
PlanificateurRappels creerPlanificateurRappels() => const SansRappels();

/// Pas de biométrie liée à une clé matérielle dans le navigateur.
CoffreBiometrique creerCoffreBiometrique() => const _SansBiometrie();

HeureReseau creerHeureReseau() => HeureReseauMemeOrigine();

Future<EmplacementBase> creerEmplacementBase(CoffreCles coffre) async {
  // Demande au navigateur de ne pas évincer les données sous pression de
  // stockage (sans garantie : l'utilisateur peut toujours les effacer).
  try {
    await web.window.navigator.storage.persist().toDart;
  } on Object {
    // Refus ou API absente : la sauvegarde chiffrée reste le filet.
  }
  return EmplacementNavigateur(coffre);
}

final class _SansBiometrie implements CoffreBiometrique {
  const _SansBiometrie();

  @override
  Future<bool> disponible() async => false;

  @override
  Future<void> enregistrer(String jeton) async =>
      throw UnsupportedError('biométrie indisponible sur le web');

  @override
  Future<String?> lire() async => null;

  @override
  Future<void> effacer() async {}
}
