import '../argent/gnf.dart';
import '../journal/entree_journal.dart';
import '../journal/registre_journal.dart';
import '../temps/jour.dart';
import 'evenements.dart';
import 'modele.dart';

/// Projection : état des finances reconstruit en rejouant le journal.
///
/// Seul [appliquer] la modifie. Le décideur ne fait que la lire.
final class EtatFinances {
  int? jourDePaie;

  /// Nouveau jour de paie, appliqué à la prochaine clôture.
  int? jourDePaieAVenir;

  /// Historique du minimum d'épargne (Q3 bis) : (effet, pourcentage).
  final List<(Jour, int)> minimumsEpargne = [];
  String? coffreFinDePeriode;

  /// Période de paie en cours (la plus ancienne non clôturée).
  PeriodeDePaie? periodeOuverte;

  final Map<String, Compte> comptes = {};
  final Map<String, Categorie> categories = {};
  final Map<String, Engagement> engagements = {};
  final Map<String, Coffre> coffres = {};

  /// Q2 : dus reportés au revenu suivant.
  final Map<String, Gnf> arrieresEngagements = {};
  final Map<String, Gnf> arrieresCoffres = {};

  /// Disponible à dépenser, par période (clé = début ISO).
  final Map<String, Gnf> disponibles = {};

  /// Q14 : reste non utilisé des réserves d'engagement payées, versé au
  /// coffre de fin de période à la clôture.
  final Map<String, Gnf> restesFinPeriode = {};

  /// Dépenses par catégorie et période (clé `categorie|periode`).
  final Map<String, Gnf> depensesCategorie = {};

  /// Périodes dont les obligations R1 ont été prélevées par un salaire.
  final Set<String> obligationsReclamees = {};
  final Set<String> periodesCloturees = {};

  final List<PersonneDeConfiance> personnesDeConfiance = [];

  /// Dernier pas TOTP consommé par contact (usage unique).
  final Map<String, int> derniersPas = {};

  /// Trimestres civils où l'urgence a été utilisée (Q9).
  final Set<String> trimestresUrgence = {};

  /// Opérations annulables, par séquence.
  final Map<int, EntreeJournal> operations = {};
  final Set<int> annulees = {};

  /// Revenus non annulés, dans l'ordre.
  final List<int> revenus = [];

  /// Identifiants des opérations (revenus, dépenses, transferts…).
  final Set<String> idsOperations = {};

  int derniereSequence = 0;

  bool get configure => jourDePaie != null;

  PeriodeDePaie periodeDe(Jour j) => PeriodeDePaie.contenant(j, jourDePaie!);

  Gnf disponible(PeriodeDePaie p) => disponibles[p.cle] ?? Gnf.zero;

  Gnf depenseCategorie(String categorie, PeriodeDePaie p) =>
      depensesCategorie['$categorie|${p.cle}'] ?? Gnf.zero;

  int minimumEpargnePour(PeriodeDePaie p) {
    var r = 0;
    for (final (effet, pct) in minimumsEpargne) {
      if (effet < p.fin) r = pct;
    }
    return r;
  }

  int get minimumEpargneActuel =>
      minimumsEpargne.isEmpty ? 0 : minimumsEpargne.last.$2;

  Categorie? get categorieFrais {
    for (final c in categories.values) {
      if (c.frais) return c;
    }
    return null;
  }

  /// Personne de confiance active le jour [j].
  PersonneDeConfiance? personneActive(Jour j) {
    PersonneDeConfiance? r;
    for (final p in personnesDeConfiance) {
      if (p.effet <= j) r = p;
    }
    return r;
  }

  /// Remplacement demandé, pas encore effectif le jour [j].
  PersonneDeConfiance? remplacementEnAttente(Jour j) {
    for (final p in personnesDeConfiance) {
      if (p.effet > j) return p;
    }
    return null;
  }

  Gnf get totalArrieres {
    var t = Gnf.zero;
    for (final v in arrieresEngagements.values) {
      t += v;
    }
    for (final v in arrieresCoffres.values) {
      t += v;
    }
    return t;
  }

  /// Versement R1 du coffre pour une période : versement mensuel, sans
  /// dépasser ce qui manque pour l'objectif (dus compris).
  Gnf versementDu(Coffre c) {
    if (c.aTerme) return Gnf.zero;
    final manque = c.objectif - c.solde - (arrieresCoffres[c.id] ?? Gnf.zero);
    return manque.estPositif ? Gnf.min(c.versementMensuel, manque) : Gnf.zero;
  }

  // ---------------------------------------------------------------------
  // Application des événements
  // ---------------------------------------------------------------------

  void appliquer(EntreeJournal e) {
    final d = e.donnees;
    derniereSequence = e.sequence;
    if (Ev.annulables.contains(e.type) || e.type == Ev.deblocageCoffre) {
      idsOperations.add(_s(d, 'id'));
    }
    switch (e.type) {
      case Ev.configuration:
        jourDePaie = _i(d, 'jour_de_paie');
        final j = _j(d, 'jour');
        minimumsEpargne.add((j, _i(d, 'minimum_epargne_pct')));
        periodeOuverte = periodeDe(j);
      case Ev.jourDePaieModifie:
        final nouveau = _i(d, 'jour_de_paie');
        jourDePaieAVenir = nouveau == jourDePaie ? null : nouveau;
      case Ev.minimumEpargne:
        minimumsEpargne.add((_j(d, 'effet'), _i(d, 'pourcentage')));
      case Ev.coffreFinDePeriode:
        coffreFinDePeriode = _s(d, 'coffre');
      case Ev.compteOuvert:
        final c = Compte(
          _s(d, 'id'),
          _s(d, 'nom'),
          TypeCompte.values.byName(_s(d, 'type')),
          _g(d, 'solde_initial'),
          d['operateur'] as String?,
        );
        comptes[c.id] = c;
      case Ev.compteRenomme:
        comptes[_s(d, 'id')]!.nom = _s(d, 'nom');
      case Ev.compteArchive:
        comptes[_s(d, 'id')]!.archive = true;
      case Ev.categorieCreee:
        final c = Categorie(_s(d, 'id'), _s(d, 'nom'), d['frais'] == true);
        c.plafonds.add((_j(d, 'jour'), _g(d, 'plafond')));
        categories[c.id] = c;
      case Ev.plafondModifie:
        categories[_s(d, 'id')]!.plafonds.add((
          _j(d, 'effet'),
          _g(d, 'plafond'),
        ));
      case Ev.categorieArchivee:
        categories[_s(d, 'id')]!.archive = true;
      case Ev.engagementCree:
        final g = Engagement(
          _s(d, 'id'),
          _s(d, 'nom'),
          _g(d, 'montant'),
          _i(d, 'jour_du_mois'),
          _s(d, 'compte'),
          _j(d, 'jour'),
        );
        engagements[g.id] = g;
      case Ev.engagementArrete:
        engagements[_s(d, 'id')]!.arreteLe = _j(d, 'effet');
      case Ev.coffreCree:
        final c = Coffre(
          _s(d, 'id'),
          _s(d, 'nom'),
          _g(d, 'objectif'),
          _j(d, 'echeance'),
          _g(d, 'versement_mensuel'),
          _j(d, 'jour'),
        );
        coffres[c.id] = c;
      case Ev.coffreModifie:
        coffres[_s(d, 'id')]!
          ..objectif = _g(d, 'objectif')
          ..echeance = _j(d, 'echeance')
          ..versementMensuel = _g(d, 'versement_mensuel');
      case Ev.coffreProlonge:
        coffres[_s(d, 'id')]!.echeance = _j(d, 'echeance');
      case Ev.coffreLibere:
        coffres[_s(d, 'id')]!.libere = true;
      case Ev.revenu:
        _revenu(d, 1);
        operations[e.sequence] = e;
        revenus.add(e.sequence);
      case Ev.depense:
        _depense(d, 1);
        operations[e.sequence] = e;
      case Ev.transfert:
        _transfert(d, 1);
        operations[e.sequence] = e;
      case Ev.versementCoffre:
        _versement(d, 1);
        operations[e.sequence] = e;
      case Ev.deblocageCoffre:
        final c = coffres[_s(d, 'coffre')]!;
        final m = _g(d, 'montant');
        c.solde -= m;
        _ajouterDisponible(_s(d, 'periode'), m);
      case Ev.deblocageAccorde:
        if (d['voie'] == VoieDeblocage.urgence.name) {
          trimestresUrgence.add(_s(d, 'trimestre'));
        }
        final contact = d['contact'];
        if (contact is String) derniersPas[contact] = _i(d, 'pas');
      case Ev.periodeCloturee:
        _cloture(d);
      case Ev.confianceDesignee:
        personnesDeConfiance.add(
          PersonneDeConfiance(_s(d, 'id'), _s(d, 'nom'), _j(d, 'effet')),
        );
        derniersPas[_s(d, 'id')] = _i(d, 'pas');
        final ancienne = d['contact_ancienne'];
        if (ancienne is String) derniersPas[ancienne] = _i(d, 'pas_ancienne');
      case Ev.pinReinitialise:
        derniersPas[_s(d, 'contact')] = _i(d, 'pas');
      case Ev.sauvegardeRestauree:
        break; // trace seule, sans effet sur les finances
      case typeAnnulation:
        final seq = _i(d, cleSequenceAnnulee);
        final cible = operations[seq]!;
        annulees.add(seq);
        switch (cible.type) {
          case Ev.revenu:
            _revenu(cible.donnees, -1);
            revenus.remove(seq);
          case Ev.depense:
            _depense(cible.donnees, -1);
          case Ev.transfert:
            _transfert(cible.donnees, -1);
          case Ev.versementCoffre:
            _versement(cible.donnees, -1);
        }
      default:
        throw StateError('Type d’événement inconnu : ${e.type}');
    }
  }

  void _ajouterDisponible(String periode, Gnf m) =>
      disponibles[periode] = (disponibles[periode] ?? Gnf.zero) + m;

  static Gnf _signe(Gnf m, int signe) => signe > 0 ? m : -m;

  static void _ajouter(Map<String, Gnf> carte, String cle, Gnf m) {
    final v = (carte[cle] ?? Gnf.zero) + m;
    if (v.estNul) {
      carte.remove(cle);
    } else {
      carte[cle] = v;
    }
  }

  void _revenu(Map<String, Object?> d, int signe) {
    comptes[_s(d, 'compte')]!.solde += _signe(_g(d, 'montant'), signe);
    final periode = _s(d, 'periode');
    for (final a in _liste(d, 'allocations')) {
      final m = _signe(_g(a, 'montant'), signe);
      final id = _s(a, 'id');
      final arriere = a['arriere'] == true;
      if (a['cible'] == 'engagement') {
        engagements[id]!.reserve += m;
        if (arriere) _ajouter(arrieresEngagements, id, -m);
      } else {
        coffres[id]!.solde += m;
        if (arriere) _ajouter(arrieresCoffres, id, -m);
      }
    }
    for (final a in _liste(d, 'manques')) {
      final m = _signe(_g(a, 'montant'), signe);
      _ajouter(
        a['cible'] == 'engagement' ? arrieresEngagements : arrieresCoffres,
        _s(a, 'id'),
        m,
      );
    }
    if (d['obligations_reclamees'] == true) {
      if (signe > 0) {
        obligationsReclamees.add(periode);
      } else {
        obligationsReclamees.remove(periode);
      }
    }
    _ajouterDisponible(periode, _signe(_g(d, 'disponible'), signe));
  }

  void _depense(Map<String, Object?> d, int signe) {
    final m = _signe(_g(d, 'montant'), signe);
    final frais = _signe(_g(d, 'frais'), signe);
    final periode = _s(d, 'periode');
    comptes[_s(d, 'compte')]!.solde -= m + frais;
    final cat = d['categorie'];
    if (cat is String) _ajouter(depensesCategorie, '$cat|$periode', m);
    if (!frais.estNul) {
      _ajouter(
        depensesCategorie,
        '${_s(d, 'categorie_frais')}|$periode',
        frais,
      );
      _ajouterDisponible(periode, -frais);
    }
    _ajouterDisponible(periode, -_signe(_g(d, 'part_disponible'), signe));
    final partReserve = _signe(_g(d, 'part_reserve'), signe);
    switch (d['lien']) {
      case 'engagement':
        engagements[_s(d, 'lien_id')]!
          ..reserve -= partReserve + _signe(_g(d, 'reste_fin_periode'), signe)
          ..totalPaye += m;
        _ajouter(
          restesFinPeriode,
          periode,
          _signe(_g(d, 'reste_fin_periode'), signe),
        );
      case 'coffre':
        coffres[_s(d, 'lien_id')]!.solde -= partReserve;
    }
  }

  void _transfert(Map<String, Object?> d, int signe) {
    final m = _signe(_g(d, 'montant'), signe);
    final frais = _signe(_g(d, 'frais'), signe);
    comptes[_s(d, 'source')]!.solde -= m + frais;
    comptes[_s(d, 'destination')]!.solde += m;
    if (!frais.estNul) {
      final periode = _s(d, 'periode');
      _ajouter(
        depensesCategorie,
        '${_s(d, 'categorie_frais')}|$periode',
        frais,
      );
      _ajouterDisponible(periode, -frais);
    }
  }

  void _versement(Map<String, Object?> d, int signe) {
    final m = _signe(_g(d, 'montant'), signe);
    coffres[_s(d, 'coffre')]!.solde += m;
    _ajouterDisponible(_s(d, 'periode'), -m);
  }

  void _cloture(Map<String, Object?> d) {
    final periode = _s(d, 'periode');
    final verse = _g(d, 'montant_verse');
    if (!verse.estNul) coffres[_s(d, 'coffre')]!.solde += verse;
    for (final a in _liste(d, 'arrieres')) {
      _ajouter(
        a['cible'] == 'engagement' ? arrieresEngagements : arrieresCoffres,
        _s(a, 'id'),
        _g(a, 'montant'),
      );
    }
    disponibles.remove(periode);
    restesFinPeriode.remove(periode);
    periodesCloturees.add(periode);
    final suivante = _j(d, 'suivante');
    final report = _g(d, 'report');
    if (!report.estNul) _ajouterDisponible(suivante.iso, report);
    final jour = (d['jour_de_paie'] as int?) ?? jourDePaie!;
    if (jour == jourDePaie) {
      periodeOuverte = periodeDe(suivante);
    } else {
      jourDePaie = jour;
      periodeOuverte = PeriodeDePaie.transition(suivante, jour);
    }
    jourDePaieAVenir = null;
  }

  static String _s(Map<String, Object?> d, String k) => d[k]! as String;
  static int _i(Map<String, Object?> d, String k) => d[k]! as int;
  static Gnf _g(Map<String, Object?> d, String k) => Gnf((d[k] as int?) ?? 0);
  static Jour _j(Map<String, Object?> d, String k) => Jour.iso(_s(d, k));
  static List<Map<String, Object?>> _liste(Map<String, Object?> d, String k) =>
      [
        for (final x in (d[k] as List<Object?>?) ?? const <Object?>[])
          (x! as Map).cast<String, Object?>(),
      ];
}
