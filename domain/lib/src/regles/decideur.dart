import '../argent/gnf.dart';
import '../journal/registre_journal.dart';
import '../temps/jour.dart';
import 'commandes.dart';
import 'etat.dart';
import 'evenements.dart';
import 'integrite.dart';
import 'modele.dart';
import 'refus.dart';

/// Ce que le moteur sait au moment de décider.
final class Contexte {
  const Contexte({
    required this.instant,
    required this.horlogeFiable,
    this.pasConfiance,
    this.pasNouvelle,
    this.trimestreUrgenceStocke,
    this.derniersPasStockes = const {},
    this.urgenceAutorisee = true,
    this.appareilCompromis = false,
    this.politiqueAppareil = PolitiqueAppareilCompromis.bloquerUrgence,
  });

  /// Instant de l'horloge de confiance, UTC.
  final DateTime instant;

  /// Q19 : faux si l'écart avec l'heure réseau est suspect.
  final bool horlogeFiable;

  /// Pas TOTP vérifié du code de la personne de confiance active (déblocage
  /// ou validation d'un remplacement), `null` si absent ou faux.
  final int? pasConfiance;

  /// Pas TOTP vérifié du code de la nouvelle personne de confiance.
  final int? pasNouvelle;

  /// Q17 : copies du stockage sécurisé, qui survivent à une restauration
  /// de sauvegarde ancienne.
  final String? trimestreUrgenceStocke;
  final Map<String, int> derniersPasStockes;

  /// Faux sur le web (ADR 0012) : sans coffre matériel, le quota d'urgence
  /// ne survit pas au retour à une ancienne copie des données.
  final bool urgenceAutorisee;

  /// Q21 : vrai si le téléphone semble rooté ou jailbreaké.
  final bool appareilCompromis;

  /// Q21 : ce que [appareilCompromis] ferme parmi les déblocages R4.
  final PolitiqueAppareilCompromis politiqueAppareil;

  /// Vrai si la voie d'urgence est fermée par Q21.
  bool get urgenceFermeeParAppareil =>
      appareilCompromis &&
      politiqueAppareil != PolitiqueAppareilCompromis.avertir;

  /// Vrai si la voie de la personne de confiance est fermée par Q21.
  bool get confianceFermeeParAppareil =>
      appareilCompromis &&
      politiqueAppareil == PolitiqueAppareilCompromis.bloquerTout;

  Jour get aujourdhui => Jour.depuisInstant(instant);
}

/// Issue d'une commande.
sealed class Decision {
  const Decision();
}

final class Acceptee extends Decision {
  const Acceptee(this.operations);
  final List<OperationAInscrire> operations;
}

final class Refusee extends Decision {
  const Refusee(this.refus);
  final Refus refus;

  @override
  String toString() => 'Refusee(${refus.code.name})';
}

/// La commande n'est possible que par un déblocage R4.
final class DeblocageRequis extends Decision {
  const DeblocageRequis(
    this.besoins, {
    this.urgenceAutorisee = true,
    this.appareilCompromis = false,
  });
  final List<Besoin> besoins;
  final bool urgenceAutorisee;

  /// Q21 : téléphone rooté ou jailbreaké (avertissement à l'écran).
  final bool appareilCompromis;

  /// Vrai si la voie d'urgence est ouverte et suffit pour tous les besoins
  /// (Q10). Le quota du trimestre est vérifié au moment du déblocage.
  bool get urgencePossible =>
      urgenceAutorisee && besoins.every((b) => b.urgencePossible);
}

/// Préparation d'une commande : les opérations à inscrire, et les besoins de
/// déblocage. [operations] reçoit `true` quand un déblocage est accordé.
final class _Plan {
  _Plan(this.operations, [this.besoins = const []]);
  final List<OperationAInscrire> Function(bool debloque) operations;
  final List<Besoin> besoins;
}

final class _Refus implements Exception {
  const _Refus(this.code);
  final CodeRefus code;
}

Never _refuser(CodeRefus code) => throw _Refus(code);

/// Règles R1 à R4 : fonction pure de l'état, de la commande et du contexte.
final class Decideur {
  Decideur(this.etat);

  final EtatFinances etat;

  Decision decider(Commande c, Contexte ctx, {Deblocage? deblocage}) {
    try {
      final plan = _preparer(c, ctx);
      if (plan.besoins.isEmpty) return Acceptee(plan.operations(false));
      if (deblocage == null) {
        return DeblocageRequis(
          plan.besoins,
          urgenceAutorisee:
              ctx.urgenceAutorisee && !ctx.urgenceFermeeParAppareil,
          appareilCompromis: ctx.appareilCompromis,
        );
      }
      final accord = _validerDeblocage(deblocage, plan.besoins, ctx);
      return Acceptee([accord, ...plan.operations(true)]);
    } on _Refus catch (r) {
      return Refusee(Refus(r.code));
    } on DepassementCapaciteGnf {
      return const Refusee(Refus(CodeRefus.montantInvalide));
    }
  }

  /// Clôture de la plus ancienne période échue (Q2, Q4, Q14), ou `null`.
  /// Le moteur l'inscrit puis rappelle jusqu'à `null`.
  OperationAInscrire? prochaineCloture(Contexte ctx) {
    final p = etat.periodeOuverte;
    if (p == null || ctx.aujourdhui < p.fin) return null;
    final dispo = etat.disponible(p);
    var verse =
        Gnf.max(dispo, Gnf.zero) + (etat.restesFinPeriode[p.cle] ?? Gnf.zero);
    var report = Gnf.min(dispo, Gnf.zero);
    final coffre = etat.coffreFinDePeriode;
    if (coffre == null) {
      report += verse;
      verse = Gnf.zero;
    }
    final arrieres = <Map<String, Object?>>[];
    if (!etat.obligationsReclamees.contains(p.cle)) {
      for (final g in etat.engagements.values) {
        if (g.creeLe <= p.debut && g.actifPendant(p)) {
          arrieres.add(_ligne('engagement', g.id, g.montant));
        }
      }
      for (final k in etat.coffres.values) {
        final du = etat.versementDu(k);
        if (k.creeLe <= p.debut && du.estPositif) {
          arrieres.add(_ligne('coffre', k.id, du));
        }
      }
    }
    return OperationAInscrire(Ev.periodeCloturee, {
      'periode': p.cle,
      'suivante': p.fin.iso,
      'coffre': coffre,
      'montant_verse': verse.valeur,
      'report': report.valeur,
      'arrieres': arrieres,
      'jour_de_paie': etat.jourDePaieAVenir ?? etat.jourDePaie,
    });
  }

  // -------------------------------------------------------------------
  // Déblocage (R4)
  // -------------------------------------------------------------------

  OperationAInscrire _validerDeblocage(
    Deblocage d,
    List<Besoin> besoins,
    Contexte ctx,
  ) {
    if (d.motif.trim().isEmpty) _refuser(CodeRefus.motifObligatoire);
    if (!ctx.horlogeFiable) _refuser(CodeRefus.horlogeNonFiable);
    final trimestre = ctx.aujourdhui.trimestre;
    final donnees = <String, Object?>{
      'motif': d.motif.trim(),
      'besoins': [for (final b in besoins) b.versDonnees()],
      'trimestre': trimestre,
      // Q21 : le déblocage accordé sur un téléphone suspect reste visible.
      if (ctx.appareilCompromis) 'appareil_compromis': true,
    };
    switch (d) {
      case DeblocageConfiance():
        if (ctx.confianceFermeeParAppareil) {
          _refuser(CodeRefus.appareilCompromis);
        }
        final p = etat.personneActive(ctx.aujourdhui);
        if (p == null) _refuser(CodeRefus.aucunePersonneDeConfiance);
        final pas = _pasValide(p.id, ctx.pasConfiance, ctx);
        donnees
          ..['voie'] = VoieDeblocage.confiance.name
          ..['contact'] = p.id
          ..['pas'] = pas;
      case DeblocageUrgence():
        _verifierQuotaUrgence(ctx);
        if (!besoins.every((b) => b.urgencePossible)) {
          _refuser(CodeRefus.urgenceInsuffisante);
        }
        donnees['voie'] = VoieDeblocage.urgence.name;
    }
    return OperationAInscrire(Ev.deblocageAccorde, donnees);
  }

  void _verifierQuotaUrgence(Contexte ctx) {
    if (!ctx.urgenceAutorisee) _refuser(CodeRefus.urgenceIndisponible);
    if (ctx.urgenceFermeeParAppareil) {
      _refuser(
        ctx.confianceFermeeParAppareil
            ? CodeRefus.appareilCompromis
            : CodeRefus.urgenceAppareilCompromis,
      );
    }
    final t = ctx.aujourdhui.trimestre;
    if (etat.trimestresUrgence.contains(t) || ctx.trimestreUrgenceStocke == t) {
      _refuser(CodeRefus.quotaUrgenceEpuise);
    }
  }

  /// Usage unique : le pas doit être postérieur au dernier consommé.
  int _pasValide(String contact, int? pas, Contexte ctx) {
    final dernier = [
      etat.derniersPas[contact],
      ctx.derniersPasStockes[contact],
    ].whereType<int>().fold<int>(-1, (a, b) => a > b ? a : b);
    if (pas == null || pas <= dernier) _refuser(CodeRefus.codeInvalide);
    return pas;
  }

  // -------------------------------------------------------------------
  // Commandes
  // -------------------------------------------------------------------

  _Plan _preparer(Commande c, Contexte ctx) {
    if (c is Configurer) return _configurer(c, ctx);
    if (c is ConsignerRestauration) return _consignerRestauration(c);
    if (!etat.configure) _refuser(CodeRefus.configurationAbsente);
    return switch (c) {
      Configurer() => throw StateError('traité plus haut'),
      ModifierJourDePaie() => _modifierJourDePaie(c),
      ChoisirCoffreFinDePeriode() => _choisirCoffreFin(c),
      ModifierMinimumEpargne() => _modifierMinimum(c, ctx),
      OuvrirCompte() => _ouvrirCompte(c),
      RenommerCompte() => _simple(() {
        _compte(c.id, actif: false);
        _nom(c.nom);
        return _op(Ev.compteRenomme, {'id': c.id, 'nom': c.nom.trim()});
      }),
      ArchiverCompte() => _simple(() {
        _compte(c.id);
        return _op(Ev.compteArchive, {'id': c.id});
      }),
      CreerCategorie() => _creerCategorie(c, ctx),
      ModifierPlafond() => _modifierPlafond(c, ctx),
      ArchiverCategorie() => _simple(() {
        _categorie(c.id);
        return _op(Ev.categorieArchivee, {'id': c.id});
      }),
      CreerEngagement() => _creerEngagement(c, ctx),
      ArreterEngagement() => _arreterEngagement(c),
      CreerCoffre() => _creerCoffre(c, ctx),
      ModifierCoffre() => _modifierCoffre(c, ctx),
      ProlongerCoffre() => _prolongerCoffre(c, ctx),
      LibererCoffre() => _libererCoffre(c, ctx),
      SaisirRevenu() => _saisirRevenu(c, ctx),
      SaisirDepense() => _saisirDepense(c, ctx),
      Transferer() => _transferer(c, ctx),
      VerserDansCoffre() => _verserDansCoffre(c),
      DebloquerCoffre() => _debloquerCoffre(c),
      Annuler() => _annuler(c, ctx),
      DesignerPersonneDeConfiance() => _designer(c, ctx),
      RemplacerPersonneDeConfiance() => _remplacer(c, ctx),
      ReinitialiserPin() => _reinitialiserPin(ctx),
      ConsignerRestauration() => throw StateError('traité plus haut'),
    };
  }

  _Plan _simple(OperationAInscrire Function() f) {
    final op = f();
    return _Plan((_) => [op]);
  }

  static OperationAInscrire _op(String type, Map<String, Object?> d) =>
      OperationAInscrire(type, d);

  static Map<String, Object?> _ligne(String cible, String id, Gnf m) => {
    'cible': cible,
    'id': id,
    'montant': m.valeur,
  };

  _Plan _configurer(Configurer c, Contexte ctx) {
    if (etat.configure) _refuser(CodeRefus.configurationDejaFaite);
    if (c.jourDePaie < 1 || c.jourDePaie > 31) _refuser(CodeRefus.jourInvalide);
    _pourcentageMinimum(c.minimumEpargnePct);
    return _Plan(
      (_) => [
        _op(Ev.configuration, {
          'jour_de_paie': c.jourDePaie,
          'minimum_epargne_pct': c.minimumEpargnePct,
          'jour': ctx.aujourdhui.iso,
        }),
      ],
    );
  }

  /// Le minimum d'épargne ne descend jamais à 0 : ce serait désactiver
  /// la règle depuis un réglage.
  static void _pourcentageMinimum(int p) {
    if (p < 1 || p > 100) _refuser(CodeRefus.pourcentageInvalide);
  }

  _Plan _modifierJourDePaie(ModifierJourDePaie c) {
    if (c.jourDePaie < 1 || c.jourDePaie > 31) _refuser(CodeRefus.jourInvalide);
    return _Plan(
      (_) => [
        _op(Ev.jourDePaieModifie, {
          'jour_de_paie': c.jourDePaie,
          'effet': etat.periodeOuverte!.fin.iso,
        }),
      ],
    );
  }

  _Plan _choisirCoffreFin(ChoisirCoffreFinDePeriode c) {
    final k = _coffre(c.coffre);
    if (k.aTerme) _refuser(CodeRefus.coffreATerme);
    return _Plan(
      (_) => [
        _op(Ev.coffreFinDePeriode, {'coffre': k.id}),
      ],
    );
  }

  _Plan _modifierMinimum(ModifierMinimumEpargne c, Contexte ctx) {
    _pourcentageMinimum(c.pourcentage);
    final p = etat.periodeOuverte!;
    // Hausse : tout de suite. Baisse : à la période suivante (comme Q6).
    final effet = c.pourcentage >= etat.minimumEpargnePour(p)
        ? ctx.aujourdhui
        : p.fin;
    return _Plan(
      (_) => [
        _op(Ev.minimumEpargne, {
          'pourcentage': c.pourcentage,
          'effet': effet.iso,
        }),
      ],
    );
  }

  _Plan _ouvrirCompte(OuvrirCompte c) {
    if (etat.comptes.containsKey(c.id)) {
      _refuser(CodeRefus.identifiantDejaUtilise);
    }
    _nom(c.nom);
    if (c.soldeInitial.estNegatif && !c.type.decouvertAutorise) {
      _refuser(CodeRefus.soldeInsuffisant);
    }
    return _Plan(
      (_) => [
        _op(Ev.compteOuvert, {
          'id': c.id,
          'nom': c.nom.trim(),
          'type': c.type.name,
          'solde_initial': c.soldeInitial.valeur,
          'operateur': c.operateur,
        }),
      ],
    );
  }

  _Plan _creerCategorie(CreerCategorie c, Contexte ctx) {
    if (etat.categories.containsKey(c.id)) {
      _refuser(CodeRefus.identifiantDejaUtilise);
    }
    _nom(c.nom);
    if (c.plafond.estNegatif) _refuser(CodeRefus.montantInvalide);
    if (c.frais && etat.categorieFrais != null) {
      _refuser(CodeRefus.categorieFraisExistante);
    }
    return _Plan(
      (_) => [
        _op(Ev.categorieCreee, {
          'id': c.id,
          'nom': c.nom.trim(),
          'plafond': c.plafond.valeur,
          'frais': c.frais,
          'jour': ctx.aujourdhui.iso,
        }),
      ],
    );
  }

  _Plan _modifierPlafond(ModifierPlafond c, Contexte ctx) {
    final cat = _categorie(c.categorie);
    if (c.plafond.estNegatif) _refuser(CodeRefus.montantInvalide);
    final p = etat.periodeOuverte!;
    final actuel = cat.plafondPour(p);
    OperationAInscrire op(Jour effet) => _op(Ev.plafondModifie, {
      'id': cat.id,
      'plafond': c.plafond.valeur,
      'effet': effet.iso,
    });
    // Q6 : baisse libre et immédiate.
    if (c.plafond <= actuel) return _Plan((_) => [op(ctx.aujourdhui)]);
    // Hausse : période suivante, ou tout de suite par R4.
    if (!c.immediat) return _Plan((_) => [op(p.fin)]);
    return _Plan((_) => [op(ctx.aujourdhui)], [
      HaussePlafondImmediate(cat.id, actuel, c.plafond),
    ]);
  }

  _Plan _creerEngagement(CreerEngagement c, Contexte ctx) {
    if (etat.engagements.containsKey(c.id)) {
      _refuser(CodeRefus.identifiantDejaUtilise);
    }
    _nom(c.nom);
    if (!c.montant.estPositif) _refuser(CodeRefus.montantInvalide);
    if (c.jourDuMois < 1 || c.jourDuMois > 31) _refuser(CodeRefus.jourInvalide);
    _compte(c.compte);
    return _Plan(
      (_) => [
        _op(Ev.engagementCree, {
          'id': c.id,
          'nom': c.nom.trim(),
          'montant': c.montant.valeur,
          'jour_du_mois': c.jourDuMois,
          'compte': c.compte,
          'jour': ctx.aujourdhui.iso,
        }),
      ],
    );
  }

  _Plan _arreterEngagement(ArreterEngagement c) {
    final g = etat.engagements[c.id] ?? _refuser(CodeRefus.engagementInconnu);
    if (g.arreteLe != null) _refuser(CodeRefus.engagementInconnu);
    // Effet à la période suivante : la réserve en cours reste due.
    return _Plan(
      (_) => [
        _op(Ev.engagementArrete, {
          'id': g.id,
          'effet': etat.periodeOuverte!.fin.iso,
        }),
      ],
    );
  }

  _Plan _creerCoffre(CreerCoffre c, Contexte ctx) {
    if (etat.coffres.containsKey(c.id)) {
      _refuser(CodeRefus.identifiantDejaUtilise);
    }
    _nom(c.nom);
    if (!c.objectif.estPositif || !c.versementMensuel.estPositif) {
      _refuser(CodeRefus.montantInvalide);
    }
    if (c.echeance <= ctx.aujourdhui) _refuser(CodeRefus.echeanceInvalide);
    return _Plan(
      (_) => [
        _op(Ev.coffreCree, {
          'id': c.id,
          'nom': c.nom.trim(),
          'objectif': c.objectif.valeur,
          'echeance': c.echeance.iso,
          'versement_mensuel': c.versementMensuel.valeur,
          'jour': ctx.aujourdhui.iso,
        }),
      ],
    );
  }

  _Plan _modifierCoffre(ModifierCoffre c, Contexte ctx) {
    final k = _coffre(c.id);
    if (!c.objectif.estPositif || !c.versementMensuel.estPositif) {
      _refuser(CodeRefus.montantInvalide);
    }
    if (c.echeance <= ctx.aujourdhui) _refuser(CodeRefus.echeanceInvalide);
    final ops = [
      _op(Ev.coffreModifie, {
        'id': k.id,
        'objectif': c.objectif.valeur,
        'echeance': c.echeance.iso,
        'versement_mensuel': c.versementMensuel.valeur,
      }),
    ];
    // Q7 : plus strict = libre ; sinon R4.
    final plusStrict =
        c.objectif >= k.objectif &&
        c.echeance >= k.echeance &&
        c.versementMensuel >= k.versementMensuel;
    return _Plan((_) => ops, [if (!plusStrict) AssouplissementCoffre(k.id)]);
  }

  _Plan _prolongerCoffre(ProlongerCoffre c, Contexte ctx) {
    final k = _coffre(c.id);
    _echeanceDepassee(k, ctx);
    if (c.echeance <= ctx.aujourdhui) _refuser(CodeRefus.echeanceInvalide);
    return _Plan(
      (_) => [
        _op(Ev.coffreProlonge, {'id': k.id, 'echeance': c.echeance.iso}),
      ],
    );
  }

  _Plan _libererCoffre(LibererCoffre c, Contexte ctx) {
    final k = _coffre(c.id);
    _echeanceDepassee(k, ctx);
    return _Plan(
      (_) => [
        _op(Ev.coffreLibere, {'id': k.id}),
      ],
    );
  }

  /// Q11 : prolonger ou libérer n'est possible qu'à échéance passée sans
  /// objectif atteint, avec une horloge fiable (Q19).
  void _echeanceDepassee(Coffre k, Contexte ctx) {
    if (k.aTerme) _refuser(CodeRefus.coffreATerme);
    if (!ctx.horlogeFiable) _refuser(CodeRefus.horlogeNonFiable);
    if (!k.echeanceDepassee(ctx.aujourdhui, horlogeFiable: true)) {
      _refuser(CodeRefus.echeanceNonAtteinte);
    }
  }

  // ----- Revenus (R1) -----

  _Plan _saisirRevenu(SaisirRevenu c, Contexte ctx) {
    _idOperation(c.id);
    if (etat.coffreFinDePeriode == null) {
      _refuser(CodeRefus.coffreFinDePeriodeAbsent);
    }
    if (!c.montant.estPositif) _refuser(CodeRefus.montantInvalide);
    final compte = _compte(c.compte);
    final p = _periodeOuverte(c.jour, ctx);
    // Lève DepassementCapaciteGnf (→ montantInvalide) avant toute écriture.
    compte.solde + c.montant;

    var reste = c.montant;
    final allocations = <Map<String, Object?>>[];
    final manques = <Map<String, Object?>>[];
    void allouer(String cible, String id, Gnf du, {required bool arriere}) {
      final m = Gnf.min(reste, du);
      if (m.estPositif) {
        allocations.add({..._ligne(cible, id, m), 'arriere': arriere});
        reste -= m;
      }
      if (!arriere && m < du) manques.add(_ligne(cible, id, du - m));
    }

    final salaire = c.nature == NatureRevenu.salaire;
    final reclame = salaire && !etat.obligationsReclamees.contains(p.cle);

    // Q2 : engagements d'abord (dus reportés puis période), puis coffres.
    for (final MapEntry(:key, :value) in etat.arrieresEngagements.entries) {
      allouer('engagement', key, value, arriere: true);
    }
    if (reclame) {
      for (final g in etat.engagements.values) {
        if (g.actifPendant(p)) {
          allouer('engagement', g.id, g.montant, arriere: false);
        }
      }
    }
    for (final MapEntry(:key, :value) in etat.arrieresCoffres.entries) {
      allouer('coffre', key, value, arriere: true);
    }
    if (reclame) {
      for (final k in etat.coffres.values) {
        final du = etat.versementDu(k);
        if (du.estPositif) allouer('coffre', k.id, du, arriere: false);
      }
    }

    if (salaire) {
      if (c.repartition.isNotEmpty) _refuser(CodeRefus.repartitionInvalide);
    } else {
      // Q1 / Q3 bis : l'utilisateur répartit, au moins le minimum en coffre.
      var somme = 0;
      for (final MapEntry(key: id, value: pct) in c.repartition.entries) {
        if (pct < 1 || pct > 100) _refuser(CodeRefus.pourcentageInvalide);
        final k = _coffre(id);
        if (k.aTerme) _refuser(CodeRefus.coffreATerme);
        somme += pct;
      }
      if (somme > 100) _refuser(CodeRefus.pourcentageInvalide);
      if (somme < etat.minimumEpargnePour(p)) {
        _refuser(CodeRefus.epargneMinimaleNonRespectee);
      }
      final base = reste;
      for (final MapEntry(key: id, value: pct) in c.repartition.entries) {
        // L'épargne est arrondie vers le haut (ADR 0002).
        final part = Gnf.min(
          base.pourcentage(pct, arrondi: Arrondi.versLeHaut),
          reste,
        );
        if (part.estPositif) {
          allocations.add({..._ligne('coffre', id, part), 'arriere': false});
          reste -= part;
        }
      }
    }

    final op = _op(Ev.revenu, {
      'id': c.id,
      'compte': compte.id,
      'montant': c.montant.valeur,
      'jour': c.jour.iso,
      'periode': p.cle,
      'nature': c.nature.name,
      'note': c.note,
      'obligations_reclamees': reclame,
      'allocations': allocations,
      'manques': manques,
      'disponible': reste.valeur,
    });
    return _Plan((_) => [op]);
  }

  // ----- Dépenses (R2, Q11, Q14) -----

  _Plan _saisirDepense(SaisirDepense c, Contexte ctx) {
    _idOperation(c.id);
    if (!c.montant.estPositif || c.frais.estNegatif) {
      _refuser(CodeRefus.montantInvalide);
    }
    final compte = _compte(c.compte);
    final p = _periodeOuverte(c.jour, ctx);
    _soldeSuffisant(compte, c.montant + c.frais);
    final besoins = <Besoin>[];
    // Dépenses par catégorie (R2), frais compris (Q15).
    final parCategorie = <String, Gnf>{};
    String? categorieFrais;
    if (c.frais.estPositif) {
      final cat = etat.categorieFrais;
      if (cat == null || cat.archive) _refuser(CodeRefus.categorieFraisAbsente);
      categorieFrais = cat.id;
      parCategorie[cat.id] = c.frais;
    }
    var partReserve = Gnf.zero;
    var reste = Gnf.zero;
    String? lien;
    final lienDepense = c.lien;

    switch (lienDepense) {
      case null:
        if (c.categorie == null) _refuser(CodeRefus.categorieObligatoire);
        final cat = _categorie(c.categorie!);
        parCategorie[cat.id] = (parCategorie[cat.id] ?? Gnf.zero) + c.montant;
      case LienEngagement(:final id):
        if (c.categorie != null) _refuser(CodeRefus.categorieInterdite);
        final g = etat.engagements[id] ?? _refuser(CodeRefus.engagementInconnu);
        partReserve = Gnf.min(g.reserve, c.montant);
        reste = g.reserve - partReserve;
        lien = 'engagement';
      case LienCoffre(:final id):
        if (c.categorie != null) _refuser(CodeRefus.categorieInterdite);
        final k = _coffre(id);
        partReserve = Gnf.min(k.solde, c.montant);
        if (!k.aTerme && partReserve.estPositif) {
          besoins.add(RetraitCoffre(k.id, partReserve, k.solde));
        }
        lien = 'coffre';
    }
    for (final MapEntry(key: id, value: m) in parCategorie.entries) {
      final cat = etat.categories[id]!;
      final total = etat.depenseCategorie(id, p) + m;
      final plafond = cat.plafondPour(p);
      if (total > plafond) besoins.add(DepassementPlafond(id, plafond, total));
    }
    final partDisponible = c.montant - partReserve;
    _disponibleSuffisant(p, partDisponible + c.frais, besoins);

    return _Plan(
      (debloque) => [
        _op(Ev.depense, {
          'id': c.id,
          'compte': compte.id,
          'montant': c.montant.valeur,
          'jour': c.jour.iso,
          'periode': p.cle,
          'categorie': c.categorie,
          'note': c.note,
          'lien': lien,
          'lien_id': lienDepense?.id,
          'part_reserve': partReserve.valeur,
          'part_disponible': partDisponible.valeur,
          'reste_fin_periode': reste.valeur,
          'frais': c.frais.valeur,
          'categorie_frais': categorieFrais,
          // R2 : marquée « dépassement », visible et définitive.
          'depassement': debloque,
        }),
      ],
      besoins,
    );
  }

  void _disponibleSuffisant(
    PeriodeDePaie p,
    Gnf montant,
    List<Besoin> besoins,
  ) {
    final apres = etat.disponible(p) - montant;
    if (apres.estNegatif && montant.estPositif) {
      besoins.add(DisponibleInsuffisant(Gnf.min(-apres, montant)));
    }
  }

  _Plan _transferer(Transferer c, Contexte ctx) {
    _idOperation(c.id);
    if (!c.montant.estPositif || c.frais.estNegatif) {
      _refuser(CodeRefus.montantInvalide);
    }
    if (c.source == c.destination) _refuser(CodeRefus.memeCompte);
    final source = _compte(c.source);
    _compte(c.destination).solde + c.montant;
    final p = _periodeOuverte(c.jour, ctx);
    _soldeSuffisant(source, c.montant + c.frais);
    final besoins = <Besoin>[];
    String? categorieFrais;
    if (c.frais.estPositif) {
      final cat = etat.categorieFrais;
      if (cat == null || cat.archive) _refuser(CodeRefus.categorieFraisAbsente);
      categorieFrais = cat.id;
      final total = etat.depenseCategorie(cat.id, p) + c.frais;
      final plafond = cat.plafondPour(p);
      if (total > plafond) {
        besoins.add(DepassementPlafond(cat.id, plafond, total));
      }
      _disponibleSuffisant(p, c.frais, besoins);
    }
    return _Plan(
      (debloque) => [
        _op(Ev.transfert, {
          'id': c.id,
          'source': c.source,
          'destination': c.destination,
          'montant': c.montant.valeur,
          'frais': c.frais.valeur,
          'categorie_frais': categorieFrais,
          'jour': c.jour.iso,
          'periode': p.cle,
          'depassement': debloque,
        }),
      ],
      besoins,
    );
  }

  // ----- Coffres (R3) -----

  _Plan _verserDansCoffre(VerserDansCoffre c) {
    _idOperation(c.id);
    final k = _coffre(c.coffre);
    if (k.aTerme) _refuser(CodeRefus.coffreATerme);
    if (!c.montant.estPositif) _refuser(CodeRefus.montantInvalide);
    final p = etat.periodeOuverte!;
    if (c.montant > etat.disponible(p)) {
      _refuser(CodeRefus.disponibleInsuffisant);
    }
    return _Plan(
      (_) => [
        _op(Ev.versementCoffre, {
          'id': c.id,
          'coffre': k.id,
          'montant': c.montant.valeur,
          'periode': p.cle,
        }),
      ],
    );
  }

  _Plan _debloquerCoffre(DebloquerCoffre c) {
    _idOperation(c.id);
    final k = _coffre(c.coffre);
    // Q11 : l'argent d'un coffre à terme ne sort que par une dépense liée.
    if (k.aTerme) _refuser(CodeRefus.coffreATerme);
    if (!c.montant.estPositif || c.montant > k.solde) {
      _refuser(CodeRefus.montantInvalide);
    }
    return _Plan(
      (_) => [
        _op(Ev.deblocageCoffre, {
          'id': c.id,
          'coffre': k.id,
          'montant': c.montant.valeur,
          'periode': etat.periodeOuverte!.cle,
        }),
      ],
      [RetraitCoffre(k.id, c.montant, k.solde)],
    );
  }

  // ----- Annulation (R5, Q8) -----

  _Plan _annuler(Annuler c, Contexte ctx) {
    if (c.motif.trim().isEmpty) _refuser(CodeRefus.motifObligatoire);
    if (etat.annulees.contains(c.sequence)) {
      _refuser(CodeRefus.operationDejaAnnulee);
    }
    final cible = etat.operations[c.sequence];
    if (cible == null) {
      _refuser(
        c.sequence >= 1 && c.sequence <= etat.derniereSequence
            ? CodeRefus.operationNonAnnulable
            : CodeRefus.operationInconnue,
      );
    }
    final d = cible.donnees;
    final periode = d['periode']! as String;
    if (etat.periodesCloturees.contains(periode)) {
      _refuser(CodeRefus.periodeCloturee);
    }
    final besoins = <Besoin>[];
    final recent =
        ctx.instant.difference(cible.horodatage) <= const Duration(hours: 24);
    Gnf g(String k) => Gnf(d[k]! as int);

    switch (cible.type) {
      case Ev.depense:
        if (!recent) besoins.add(AnnulationProtegee(c.sequence));
      case Ev.transfert:
        _soldeSuffisant(etat.comptes[d['destination']]!, g('montant'));
        if (!recent) besoins.add(AnnulationProtegee(c.sequence));
      case Ev.versementCoffre:
        besoins.add(AnnulationProtegee(c.sequence));
        final k = etat.coffres[d['coffre']]!;
        if (k.solde < g('montant')) _refuser(CodeRefus.annulationImpossible);
        besoins.add(RetraitCoffre(k.id, g('montant'), k.solde));
      case Ev.revenu:
        besoins.add(AnnulationProtegee(c.sequence));
        // Seul le dernier revenu s'annule : les dus et les réserves des
        // revenus suivants en dépendent.
        if (etat.revenus.last != c.sequence) {
          _refuser(CodeRefus.annulationImpossible);
        }
        _soldeSuffisant(etat.comptes[d['compte']]!, g('montant'));
        final parCoffre = <String, Gnf>{};
        for (final a
            in (d['allocations']! as List<Object?>)
                .cast<Map<String, Object?>>()) {
          final m = Gnf(a['montant']! as int);
          final id = a['id']! as String;
          if (a['cible'] == 'engagement') {
            if (etat.engagements[id]!.reserve < m) {
              _refuser(CodeRefus.annulationImpossible);
            }
          } else {
            parCoffre[id] = (parCoffre[id] ?? Gnf.zero) + m;
          }
        }
        for (final MapEntry(key: id, value: m) in parCoffre.entries) {
          final k = etat.coffres[id]!;
          if (k.solde < m) _refuser(CodeRefus.annulationImpossible);
          besoins.add(RetraitCoffre(id, m, k.solde));
        }
        _disponibleSuffisant(etat.periodeOuverte!, g('disponible'), besoins);
    }
    return _Plan(
      (_) => [
        _op(typeAnnulation, {
          cleSequenceAnnulee: c.sequence,
          'motif': c.motif.trim(),
        }),
      ],
      besoins,
    );
  }

  // ----- Personne de confiance (R4, Q12, Q13) -----

  _Plan _designer(DesignerPersonneDeConfiance c, Contexte ctx) {
    if (etat.personnesDeConfiance.isNotEmpty) {
      _refuser(CodeRefus.personneDeConfianceDejaDesignee);
    }
    _nom(c.nom);
    final pas = _pasValide(c.id, ctx.pasNouvelle, ctx);
    return _Plan(
      (_) => [
        _op(Ev.confianceDesignee, {
          'id': c.id,
          'nom': c.nom.trim(),
          'effet': ctx.aujourdhui.iso,
          'pas': pas,
        }),
      ],
    );
  }

  _Plan _remplacer(RemplacerPersonneDeConfiance c, Contexte ctx) {
    final active = etat.personneActive(ctx.aujourdhui);
    if (active == null) _refuser(CodeRefus.aucunePersonneDeConfiance);
    if (etat.remplacementEnAttente(ctx.aujourdhui) != null) {
      _refuser(CodeRefus.remplacementEnCours);
    }
    if (etat.personnesDeConfiance.any((p) => p.id == c.id)) {
      _refuser(CodeRefus.identifiantDejaUtilise);
    }
    _nom(c.nom);
    final pas = _pasValide(c.id, ctx.pasNouvelle, ctx);
    final donnees = <String, Object?>{
      'id': c.id,
      'nom': c.nom.trim(),
      'pas': pas,
    };

    if (c.codeAncienne != null) {
      // CDC : validation de l'ancienne et 7 jours d'attente.
      final pasAncienne = _pasValide(active.id, ctx.pasConfiance, ctx);
      donnees
        ..['effet'] = ctx.aujourdhui.ajouterJours(7).iso
        ..['contact_ancienne'] = active.id
        ..['pas_ancienne'] = pasAncienne;
      return _Plan((_) => [_op(Ev.confianceDesignee, donnees)]);
    }

    // Q13 : sans l'ancienne, l'urgence du trimestre est consommée et l'effet
    // attend 30 jours.
    final accord = _validerDeblocage(DeblocageUrgence(motif: c.motif), const [
      RemplacementSansAncienne(),
    ], ctx);
    donnees['effet'] = ctx.aujourdhui.ajouterJours(30).iso;
    return _Plan((_) => [accord, _op(Ev.confianceDesignee, donnees)]);
  }

  // ----- Accès (Q16) et sauvegarde -----

  /// Q16 : le code de la personne de confiance active autorise un nouveau
  /// PIN. Pas de contrôle d'horloge : le code TOTP atteste lui-même l'heure,
  /// et bloquer ici enfermerait l'utilisateur hors de l'app.
  _Plan _reinitialiserPin(Contexte ctx) {
    final active = etat.personneActive(ctx.aujourdhui);
    if (active == null) _refuser(CodeRefus.aucunePersonneDeConfiance);
    final pas = _pasValide(active.id, ctx.pasConfiance, ctx);
    return _Plan(
      (_) => [
        _op(Ev.pinReinitialise, {'contact': active.id, 'pas': pas}),
      ],
    );
  }

  _Plan _consignerRestauration(ConsignerRestauration c) {
    if (c.derniereSequence < 0) _refuser(CodeRefus.operationInconnue);
    return _Plan(
      (_) => [
        _op(Ev.sauvegardeRestauree, {
          'sauvegarde_du_us': c.sauvegardeDu.toUtc().microsecondsSinceEpoch,
          'derniere_sequence': c.derniereSequence,
        }),
      ],
    );
  }

  // -------------------------------------------------------------------
  // Contrôles communs
  // -------------------------------------------------------------------

  static void _nom(String nom) {
    if (nom.trim().isEmpty) _refuser(CodeRefus.nomVide);
  }

  void _idOperation(String id) {
    if (id.isEmpty || etat.idsOperations.contains(id)) {
      _refuser(CodeRefus.identifiantDejaUtilise);
    }
  }

  Compte _compte(String id, {bool actif = true}) {
    final c = etat.comptes[id] ?? _refuser(CodeRefus.compteInconnu);
    if (actif && c.archive) _refuser(CodeRefus.compteArchive);
    return c;
  }

  Categorie _categorie(String id) {
    final c = etat.categories[id] ?? _refuser(CodeRefus.categorieInconnue);
    if (c.archive) _refuser(CodeRefus.categorieArchivee);
    return c;
  }

  Coffre _coffre(String id) =>
      etat.coffres[id] ?? _refuser(CodeRefus.coffreInconnu);

  /// Q18 : pas de solde négatif en espèces ni en Mobile Money. Ce refus ne
  /// se débloque pas : l'argent n'existe pas.
  static void _soldeSuffisant(Compte c, Gnf sortie) {
    if (!c.type.decouvertAutorise && (c.solde - sortie).estNegatif) {
      _refuser(CodeRefus.soldeInsuffisant);
    }
  }

  /// Q5 : une opération compte dans la période de sa date. Seule la période
  /// ouverte accepte des opérations ; une date future est refusée.
  PeriodeDePaie _periodeOuverte(Jour jour, Contexte ctx) {
    if (jour > ctx.aujourdhui) _refuser(CodeRefus.dateFuture);
    final p = etat.periodeOuverte!;
    if (!p.contient(jour)) _refuser(CodeRefus.periodeCloturee);
    return p;
  }
}
