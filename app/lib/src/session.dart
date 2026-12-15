import 'package:finance_data/finance_data.dart';
import 'package:finance_domain/finance_domain.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'fournisseurs.dart';

/// État d'accès à l'application (US-01).
enum EtatSession {
  /// Lecture du stockage sécurisé.
  demarrage,

  /// Aucun PIN : bienvenue, création du code ou restauration.
  premierLancement,

  /// PIN défini, saisie requise.
  verrouillee,

  /// Déverrouillée.
  ouverte,
}

final sessionProvider = NotifierProvider<Session, EtatSession>(Session.new);

class Session extends Notifier<EtatSession> {
  @override
  EtatSession build() {
    _initialiser();
    return EtatSession.demarrage;
  }

  Future<void> _initialiser() async {
    final defini = await ref.read(serviceAccesProvider).pinDefini();
    state = defini ? EtatSession.verrouillee : EtatSession.premierLancement;
  }

  /// Après un PIN, la biométrie ou une réinitialisation (Q16).
  void ouvrir() => state = EtatSession.ouverte;

  /// Verrouillage automatique (60 s) ou demandé.
  void verrouiller() {
    if (state == EtatSession.ouverte) state = EtatSession.verrouillee;
  }

  /// Q16 sans personne de confiance : efface les données et l'accès.
  ///
  /// Conservés (Q17) : quota d'urgence, codes de confiance consommés,
  /// secrets TOTP des proches, horloge.
  Future<void> effacerTout() async {
    await _fermerBase();
    final coffre = ref.read(coffreClesProvider);
    final emplacement = await ref.read(emplacementBaseProvider.future);
    await emplacement.effacer();
    await coffre.supprimer(GestionnaireCleJournal.nomEntree);
    await coffre.supprimer(MoteurRegles.clePointDeControle);
    await ref.read(serviceAccesProvider).effacer();
    // Les rappels planifiés portent noms et montants (ADR 0014).
    await ref.read(planificateurRappelsProvider).remplacer(const []);
    state = EtatSession.premierLancement;
  }

  /// Remplace les données par la sauvegarde [s] et trace la restauration.
  Future<void> restaurer(SauvegardeVerifiee s) async {
    await _fermerBase();
    final coffre = ref.read(coffreClesProvider);
    await ref
        .read(serviceSauvegardeProvider)
        .restaurer(
          s,
          emplacement: await ref.read(emplacementBaseProvider.future),
          cleBase: await GestionnaireCleBase(coffre).obtenirOuCreer(),
          coffre: coffre,
        );
    final moteur = await ref.read(moteurProvider.future);
    await moteur.executer(
      ConsignerRestauration(
        sauvegardeDu: s.creeLe,
        derniereSequence: s.nombreOperations,
      ),
    );
  }

  Future<void> _fermerBase() async {
    final base = ref.read(baseFinanceProvider);
    if (base case AsyncData(:final value)) await value.close();
    ref
      ..invalidate(moteurProvider)
      ..invalidate(baseFinanceProvider);
  }
}
