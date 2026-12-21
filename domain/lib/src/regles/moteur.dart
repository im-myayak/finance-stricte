import '../horloge/horloge_de_confiance.dart';
import '../journal/entree_journal.dart';
import '../journal/registre_journal.dart';
import '../ports/stockage_securise.dart';
import 'commandes.dart';
import 'decideur.dart';
import 'etat.dart';
import 'evenements.dart';
import 'integrite.dart';
import 'refus.dart';
import 'totp.dart';

/// Résultat d'une commande exécutée par le moteur.
sealed class Resultat {
  const Resultat();
}

final class Execute extends Resultat {
  const Execute(this.entrees);

  /// Entrées inscrites au journal (déblocage éventuel en premier).
  final List<EntreeJournal> entrees;
}

final class Refuse extends Resultat {
  const Refuse(this.refus);
  final Refus refus;

  @override
  String toString() => 'Refuse(${refus.code.name})';
}

final class DeblocageNecessaire extends Resultat {
  const DeblocageNecessaire(
    this.besoins, {
    required this.urgencePossible,
    this.appareilCompromis = false,
  });
  final List<Besoin> besoins;

  /// Q21 : téléphone rooté ou jailbreaké (avertissement à l'écran).
  final bool appareilCompromis;

  /// La voie d'urgence suffirait (limites Q10, hors quota).
  final bool urgencePossible;
}

/// Moteur de règles : seule porte d'entrée des écritures.
///
/// L'interface envoie une [Commande] ; le moteur la décide (R1–R4), inscrit
/// les événements acceptés au journal (R5) puis met à jour la projection.
final class MoteurRegles {
  MoteurRegles({
    required this._registre,
    required this._horloge,
    required this._verificateur,
    required this._stockage,
    this.urgenceAutorisee = true,
    SondeIntegrite sondeIntegrite = const SondeIntegriteNeutre(),
    this.politiqueAppareil = PolitiqueAppareilCompromis.bloquerUrgence,
  }) : _sonde = sondeIntegrite;

  /// Faux sur le web (ADR 0012) : voie d'urgence fermée, seule la personne
  /// de confiance débloque (R4 jamais assoupli).
  final bool urgenceAutorisee;

  /// Q21 : ce qu'un téléphone rooté ou jailbreaké ferme parmi les déblocages.
  final PolitiqueAppareilCompromis politiqueAppareil;
  final SondeIntegrite _sonde;

  static const String cleTrimestreUrgence = 'urgence.dernier_trimestre';

  /// Point de contrôle signé du journal, hors de la base (ADR 0007) : un
  /// journal plus court est déclaré tronqué au démarrage.
  static const String clePointDeControle = 'journal.point_de_controle';
  static String cleDernierPas(String contact) =>
      'confiance.dernier_pas.$contact';

  final RegistreJournal _registre;
  final HorlogeDeConfiance _horloge;
  final VerificateurCodeConfiance _verificateur;
  final StockageSecurise _stockage;

  EtatFinances _etat = EtatFinances();
  Future<void> _file = Future.value();

  /// Projection courante, en lecture.
  EtatFinances get etat => _etat;

  /// Vérifie le journal, reconstruit la projection et clôt les périodes
  /// échues. Lève [JournalCorrompu] si la chaîne est rompue.
  ///
  /// Le journal est revérifié en entier (il est de toute façon relu pour
  /// reconstruire la projection) et doit contenir le point de contrôle
  /// mémorisé hors de la base ([depuis] par défaut) : sinon il est tronqué.
  Future<void> ouvrir({PointDeControle? depuis}) => _enFile(() async {
    await _registre.ouvrir(
      depuis: depuis ?? await _pointDeControleStocke(),
      complet: true,
    );
    final etat = EtatFinances();
    await for (final e in _registre.lireTout()) {
      etat.appliquer(e);
    }
    _etat = etat;
    final instant = await _horloge.maintenant();
    await _cloturer(instant);
  });

  Future<Resultat> executer(Commande commande, {Deblocage? deblocage}) =>
      _enFile(() => _executer(commande, deblocage));

  /// Décide [commande] sans rien inscrire, sinon les clôtures échues : le
  /// résumé affiché avant validation (US-03), ou le déblocage à prévoir.
  Future<Decision> simuler(Commande commande) => _enFile(() async {
    final DateTime instant;
    try {
      instant = await _horloge.maintenant();
    } on HorlogeReculee {
      return const Refusee(Refus(CodeRefus.horlogeNonFiable));
    }
    await _cloturer(instant);
    final fiabilite = await _horloge.fiabilite();
    final ctx = await _contexte(commande, null, instant, fiabilite);
    return Decideur(_etat).decider(commande, ctx);
  });

  /// Journal complet, de la première entrée à la dernière (R5), en lecture.
  Stream<EntreeJournal> journal() => _registre.lireTout();

  Future<T> _enFile<T>(Future<T> Function() f) {
    final r = _file.then((_) => f());
    _file = r.then((_) {}, onError: (_) {});
    return r;
  }

  Future<Resultat> _executer(Commande commande, Deblocage? deblocage) async {
    final DateTime instant;
    try {
      instant = await _horloge.maintenant();
    } on HorlogeReculee {
      return const Refuse(Refus(CodeRefus.horlogeNonFiable));
    }
    await _cloturer(instant);
    final fiabilite = await _horloge.fiabilite();
    final ctx = await _contexte(commande, deblocage, instant, fiabilite);
    final decision = Decideur(_etat)
        .decider(commande, ctx, deblocage: deblocage);
    switch (decision) {
      case Refusee(:final refus):
        return Refuse(refus);
      case DeblocageRequis(:final besoins):
        return DeblocageNecessaire(
          besoins,
          urgencePossible: decision.urgencePossible,
          appareilCompromis: decision.appareilCompromis,
        );
      case Acceptee(:final operations):
        final entrees = await _inscrire(operations, instant);
        await _memoriser(entrees);
        return Execute(entrees);
    }
  }

  Future<List<EntreeJournal>> _inscrire(
    List<OperationAInscrire> operations,
    DateTime instant,
  ) async {
    final entrees = await _registre.inscrire(operations, instant);
    entrees.forEach(_etat.appliquer);
    final pdc = await _registre.pointDeControle();
    await _stockage.ecrire(clePointDeControle, pdc.serialiser());
    return entrees;
  }

  Future<PointDeControle?> _pointDeControleStocke() async {
    final brut = await _stockage.lire(clePointDeControle);
    if (brut == null) return null;
    final pdc = PointDeControle.deserialiser(brut);
    if (pdc == null) {
      // Valeur illisible : altération du stockage sécurisé.
      throw const JournalCorrompu(
        JournalRompu(0, CauseRupture.pointDeControleInvalide),
      );
    }
    return pdc;
  }

  Future<void> _cloturer(DateTime instant) async {
    final ctx = Contexte(instant: instant, horlogeFiable: true);
    while (true) {
      final op = Decideur(_etat).prochaineCloture(ctx);
      if (op == null) return;
      await _inscrire([op], instant);
    }
  }

  /// Q17 : quota d'urgence et derniers codes copiés hors de la base, pour
  /// survivre à la restauration d'une sauvegarde ancienne.
  Future<void> _memoriser(List<EntreeJournal> entrees) async {
    for (final e in entrees) {
      final d = e.donnees;
      if (e.type == Ev.deblocageAccorde) {
        if (d['voie'] == 'urgence') {
          await _stockage.ecrire(
            cleTrimestreUrgence,
            d['trimestre']! as String,
          );
        }
        final contact = d['contact'];
        if (contact is String) {
          await _stockage.ecrire(cleDernierPas(contact), '${d['pas']}');
        }
      }
      if (e.type == Ev.pinReinitialise) {
        await _stockage.ecrire(
          cleDernierPas(d['contact']! as String),
          '${d['pas']}',
        );
      }
      if (e.type == Ev.confianceDesignee) {
        await _stockage.ecrire(
          cleDernierPas(d['id']! as String),
          '${d['pas']}',
        );
        final ancienne = d['contact_ancienne'];
        if (ancienne is String) {
          await _stockage.ecrire(
            cleDernierPas(ancienne),
            '${d['pas_ancienne']}',
          );
        }
      }
    }
  }

  Future<Contexte> _contexte(
    Commande commande,
    Deblocage? deblocage,
    DateTime instant,
    FiabiliteHorloge fiabilite,
  ) async {
    final active = _etat.personneActive(
      Contexte(instant: instant, horlogeFiable: true).aujourdhui,
    );
    // Code de la personne active : déblocage ou validation d'un remplacement.
    final codeActive = switch ((commande, deblocage)) {
      (_, DeblocageConfiance(:final code)) => code,
      (RemplacerPersonneDeConfiance(:final codeAncienne), _) => codeAncienne,
      (ReinitialiserPin(:final code), _) => code,
      _ => null,
    };
    final (idNouvelle, codeNouvelle) = switch (commande) {
      DesignerPersonneDeConfiance(:final id, :final code) => (id, code),
      RemplacerPersonneDeConfiance(:final id, :final codeNouvelle) => (
        id,
        codeNouvelle,
      ),
      _ => (null, null),
    };
    final pasConfiance = active == null || codeActive == null
        ? null
        : await _verificateur.verifier(active.id, codeActive, instant);
    final pasNouvelle = idNouvelle == null
        ? null
        : await _verificateur.verifier(idNouvelle, codeNouvelle!, instant);

    final derniersPas = <String, int>{};
    for (final id in [active?.id, idNouvelle].whereType<String>()) {
      final v = int.tryParse(await _stockage.lire(cleDernierPas(id)) ?? '');
      if (v != null) derniersPas[id] = v;
    }
    return Contexte(
      instant: instant,
      horlogeFiable: fiabilite.autoriseOperationSensible,
      pasConfiance: pasConfiance,
      pasNouvelle: pasNouvelle,
      trimestreUrgenceStocke: await _stockage.lire(cleTrimestreUrgence),
      derniersPasStockes: derniersPas,
      urgenceAutorisee: urgenceAutorisee,
      appareilCompromis: await _appareilCompromis(),
      politiqueAppareil: politiqueAppareil,
    );
  }

  /// Q21 : une sonde en échec compte comme un téléphone compromis (refus
  /// par défaut, MASVS-RESILIENCE).
  Future<bool> _appareilCompromis() async {
    try {
      return (await _sonde.indices()).isNotEmpty;
    } on Object {
      return true;
    }
  }
}
