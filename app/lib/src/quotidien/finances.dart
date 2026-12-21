import 'dart:math';

import 'package:finance_domain/finance_domain.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../fournisseurs.dart';
import 'dialogue_deblocage.dart';

/// Révision de la projection : incrémentée après chaque commande exécutée,
/// pour que les écrans relisent [MoteurRegles.etat].
final revisionProvider = NotifierProvider<Revision, int>(Revision.new);

class Revision extends Notifier<int> {
  @override
  int build() => 0;

  void suivante() => state++;
}

/// Projection courante (lecture seule pour l'interface : les écrans ne
/// calculent rien, ils envoient des commandes au moteur).
///
/// La projection est un objet mutable, toujours le même : on notifie à
/// chaque révision, même si l'instance n'a pas changé.
final etatFinancesProvider = NotifierProvider<EtatCourant, EtatFinances?>(
  EtatCourant.new,
);

class EtatCourant extends Notifier<EtatFinances?> {
  @override
  EtatFinances? build() {
    ref.watch(revisionProvider);
    return ref.watch(moteurProvider).value?.etat;
  }

  @override
  bool updateShouldNotify(EtatFinances? previous, EtatFinances? next) => true;
}

/// Jour courant pour l'affichage (le moteur, lui, lit l'horloge de
/// confiance au moment de décider).
Jour aujourdhui(WidgetRef ref) =>
    Jour.depuisInstant(ref.read(heureSystemeProvider).maintenant());

/// Identifiant aléatoire d'une opération ou d'un objet (128 bits).
String nouvelId() {
  final r = Random.secure();
  return [
    for (var i = 0; i < 16; i++)
      r.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ].join();
}

/// Envoie [commande] au moteur. Si R2, R3 ou R4 l'exigent, propose le
/// déblocage tracé, puis réessaie avec la voie choisie. Affiche le refus.
///
/// Renvoie les entrées inscrites, ou `null` si rien n'a été inscrit.
Future<List<EntreeJournal>?> envoyer(
  BuildContext context,
  WidgetRef ref,
  Commande commande,
) async {
  final moteur = await ref.read(moteurProvider.future);
  var r = await moteur.executer(commande);
  if (r case DeblocageNecessaire(
    :final besoins,
    :final urgencePossible,
    :final appareilCompromis,
  )) {
    if (!context.mounted) return null;
    final etat = moteur.etat;
    final voie = await demanderDeblocage(
      context,
      besoins: besoins,
      urgencePossible: urgencePossible,
      appareilCompromis: appareilCompromis,
      personne: etat.personneActive(aujourdhui(ref))?.nom,
      etat: etat,
    );
    if (voie == null) return null;
    r = await moteur.executer(commande, deblocage: voie);
  }
  ref.read(revisionProvider.notifier).suivante();
  if (!context.mounted) return null;
  switch (r) {
    case Execute(:final entrees):
      return entrees;
    case Refuse(:final refus):
      signaler(context, refus.code.libelle, erreur: true);
    case DeblocageNecessaire():
      signaler(context, 'Déblocage refusé.', erreur: true);
  }
  return null;
}

/// Message bref en bas de l'écran.
void signaler(BuildContext context, String texte, {bool erreur = false}) {
  final m = ScaffoldMessenger.maybeOf(context);
  if (m == null) return;
  final couleurs = Theme.of(context).colorScheme;
  m
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(texte),
        backgroundColor: erreur ? couleurs.error : null,
      ),
    );
}
