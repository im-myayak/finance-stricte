import 'package:finance_domain/finance_domain.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../fournisseurs.dart';
import 'champs.dart';
import 'finances.dart';
import 'libelles.dart';

Map<String, String> _comptesActifs(EtatFinances e, {String? sauf}) => {
  for (final c in e.comptes.values)
    if (!c.archive && c.id != sauf) c.id: '${c.nom} (${gnf(c.solde)})',
};

String? _premier(Map<String, String> m) => m.isEmpty ? null : m.keys.first;

// ---------------------------------------------------------------------------
// Revenu (US-03, R1)
// ---------------------------------------------------------------------------

/// Saisie d'un revenu : la répartition R1 est calculée par le moteur et
/// affichée avant validation.
class FormulaireRevenu extends ConsumerStatefulWidget {
  const FormulaireRevenu({super.key});

  @override
  ConsumerState<FormulaireRevenu> createState() => _FormulaireRevenuState();
}

class _FormulaireRevenuState extends ConsumerState<FormulaireRevenu> {
  final _cle = GlobalKey<FormState>();
  final _montant = TextEditingController();
  final _note = TextEditingController();
  final Map<String, TextEditingController> _parts = {};
  final _id = nouvelId();
  String? _compte;
  NatureRevenu _nature = NatureRevenu.salaire;
  late Jour _jour = aujourdhui(ref);
  bool _occupe = false;

  @override
  void initState() {
    super.initState();
    final e = ref.read(etatFinancesProvider)!;
    _compte = _premier(_comptesActifs(e));
    for (final k in e.coffres.values.where((k) => !k.aTerme)) {
      final pct = k.id == e.coffreFinDePeriode ? e.minimumEpargneActuel : 0;
      _parts[k.id] = TextEditingController(text: pct == 0 ? '' : '$pct');
    }
  }

  @override
  void dispose() {
    _montant.dispose();
    _note.dispose();
    for (final c in _parts.values) {
      c.dispose();
    }
    super.dispose();
  }

  SaisirRevenu _commande() => SaisirRevenu(
    id: _id,
    compte: _compte!,
    montant: ChampMontant.lire(_montant)!,
    jour: _jour,
    nature: _nature,
    note: _note.text.trim().isEmpty ? null : _note.text.trim(),
    repartition: _nature == NatureRevenu.salaire
        ? const {}
        : {
            for (final MapEntry(:key, :value) in _parts.entries)
              if ((int.tryParse(value.text) ?? 0) > 0)
                key: int.parse(value.text),
          },
  );

  Future<void> _apercu() async {
    if (!_cle.currentState!.validate()) return;
    final commande = _commande();
    setState(() => _occupe = true);
    final moteur = await ref.read(moteurProvider.future);
    final decision = await moteur.simuler(commande);
    ref.read(revisionProvider.notifier).suivante();
    if (!mounted) return;
    setState(() => _occupe = false);
    switch (decision) {
      case Refusee(:final refus):
        signaler(context, refus.code.libelle, erreur: true);
        return;
      case DeblocageRequis():
        signaler(context, 'Opération impossible.', erreur: true);
        return;
      case Acceptee(:final operations):
        final ok = await showDialog<bool>(
          context: context,
          builder: (c) => _ResumeRevenu(
            donnees: operations.last.donnees,
            etat: moteur.etat,
          ),
        );
        if (ok != true || !mounted) return;
        setState(() => _occupe = true);
        final r = await envoyer(context, ref, commande);
        if (!mounted) return;
        setState(() => _occupe = false);
        if (r != null) {
          signaler(context, 'Revenu enregistré.');
          Navigator.pop(context);
        }
    }
  }

  @override
  Widget build(BuildContext context) {
    final e = ref.watch(etatFinancesProvider)!;
    final p = e.periodeOuverte!;
    final jour = aujourdhui(ref);
    return PageFormulaire(
      titre: 'Revenu',
      cle: _cle,
      action: 'Voir la répartition',
      occupe: _occupe,
      onValider: _apercu,
      enfants: [
        SegmentedButton<NatureRevenu>(
          segments: const [
            ButtonSegment(value: NatureRevenu.salaire, label: Text('Salaire')),
            ButtonSegment(
              value: NatureRevenu.autre,
              label: Text('Autre revenu'),
            ),
          ],
          selected: {_nature},
          onSelectionChanged: (s) => setState(() => _nature = s.single),
        ),
        ChampMontant(controleur: _montant, libelle: 'Montant', autofocus: true),
        ChampChoix(
          libelle: 'Compte crédité',
          options: _comptesActifs(e),
          valeur: _compte,
          onChanged: (v) => setState(() => _compte = v),
        ),
        ChampJour(
          valeur: _jour,
          premier: p.debut,
          dernier: jour,
          onChanged: (j) => setState(() => _jour = j),
        ),
        if (_nature == NatureRevenu.autre) ...[
          const SizedBox(height: 8),
          Text(
            'Part vers les coffres (au moins ${e.minimumEpargnePour(p)} % '
            'au total)',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          for (final MapEntry(:key, :value) in _parts.entries)
            TextFormField(
              controller: value,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(
                labelText: e.coffres[key]!.nom,
                suffixText: '%',
              ),
            ),
        ],
        TextFormField(
          controller: _note,
          decoration: const InputDecoration(labelText: 'Note (facultatif)'),
        ),
      ],
    );
  }
}

/// Résumé R1 avant validation : engagements, coffres, dus, disponible.
class _ResumeRevenu extends StatelessWidget {
  const _ResumeRevenu({required this.donnees, required this.etat});

  final Map<String, Object?> donnees;
  final EtatFinances etat;

  @override
  Widget build(BuildContext context) {
    final lignes = <(String, Gnf)>[];
    for (final a
        in (donnees['allocations']! as List<Object?>)
            .cast<Map<String, Object?>>()) {
      final id = a['id'];
      final nom = a['cible'] == 'engagement'
          ? etat.engagements[id]?.nom
          : etat.coffres[id]?.nom;
      final suffixe = a['arriere'] == true ? ' (dû reporté)' : '';
      lignes.add(('${nom ?? ''}$suffixe', Gnf(a['montant']! as int)));
    }
    var manque = Gnf.zero;
    for (final a
        in (donnees['manques']! as List<Object?>)
            .cast<Map<String, Object?>>()) {
      manque += Gnf(a['montant']! as int);
    }
    final texte = Theme.of(context).textTheme;
    return AlertDialog(
      title: Text('Répartition de ${gnf(Gnf(donnees['montant']! as int))}'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (nom, m) in lignes)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(nom),
                trailing: Text(gnf(m)),
              ),
            if (manque.estPositif)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: const Text('Reste dû au prochain revenu'),
                trailing: Text(gnf(manque)),
              ),
            const Divider(),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('Disponible', style: texte.titleMedium),
              trailing: Text(
                gnf(Gnf(donnees['disponible']! as int)),
                style: texte.titleMedium,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Modifier'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Valider'),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Dépense (US-04, R2, Q11, Q14) et modèles Mobile Money
// ---------------------------------------------------------------------------

enum ModeleMobileMoney {
  envoi('Envoi d’argent'),
  retrait('Retrait'),
  paiementMarchand('Paiement marchand'),
  achatCredit('Achat de crédit');

  const ModeleMobileMoney(this.libelle);
  final String libelle;
}

enum SourceDepense { categorie, engagement, coffre }

/// Modèles de saisie rapide (CDC) : compte Mobile Money pré-rempli, champ
/// pour le frais réel lu sur le SMS (pas de grille codée en dur).
Future<void> choisirModeleMobileMoney(BuildContext context) =>
    showModalBottomSheet<void>(
      context: context,
      builder: (c) => Consumer(
        builder: (c, ref, _) {
          final e = ref.watch(etatFinancesProvider)!;
          final comptes = e.comptes.values
              .where((k) => !k.archive && k.type == TypeCompte.mobileMoney)
              .toList();
          if (comptes.isEmpty) {
            return const Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'Aucun compte Mobile Money : ouvrez-en un dans Plus › Comptes.',
              ),
            );
          }
          return ListView(
            shrinkWrap: true,
            children: [
              for (final k in comptes) ...[
                ListTile(
                  title: Text(k.nom, style: Theme.of(c).textTheme.titleSmall),
                ),
                for (final m in ModeleMobileMoney.values)
                  ListTile(
                    leading: const Icon(Icons.bolt),
                    title: Text(m.libelle),
                    onTap: () {
                      Navigator.pop(c);
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => m == ModeleMobileMoney.retrait
                              ? FormulaireTransfert(source: k.id, retrait: true)
                              : FormulaireDepense(compte: k.id, modele: m),
                        ),
                      );
                    },
                  ),
              ],
            ],
          );
        },
      ),
    );

class FormulaireDepense extends ConsumerStatefulWidget {
  const FormulaireDepense({
    this.compte,
    this.modele,
    this.engagement,
    super.key,
  });

  final String? compte;
  final ModeleMobileMoney? modele;

  /// Paiement d'un engagement (US-08) : dépense liée, pré-remplie.
  final String? engagement;

  @override
  ConsumerState<FormulaireDepense> createState() => _FormulaireDepenseState();
}

class _FormulaireDepenseState extends ConsumerState<FormulaireDepense> {
  final _cle = GlobalKey<FormState>();
  final _montant = TextEditingController();
  final _frais = TextEditingController();
  final _note = TextEditingController();
  final _id = nouvelId();
  SourceDepense _source = SourceDepense.categorie;
  String? _compte;
  String? _cible;
  late Jour _jour = aujourdhui(ref);
  bool _occupe = false;

  @override
  void initState() {
    super.initState();
    final e = ref.read(etatFinancesProvider)!;
    _compte = widget.compte ?? _premier(_comptesActifs(e));
    final g = e.engagements[widget.engagement];
    if (g != null) {
      _source = SourceDepense.engagement;
      _cible = g.id;
      if (e.comptes[g.compte]?.archive == false) _compte = g.compte;
      _montant.text = '${g.montant.valeur}';
    }
    final m = widget.modele;
    if (m != null) {
      _note.text = '${m.libelle} ${e.comptes[_compte]?.nom ?? ''}'.trim();
      if (m == ModeleMobileMoney.achatCredit) {
        _cible = _categorieDevinee(e, const ['crédit', 'communication']);
      }
    }
  }

  static String? _categorieDevinee(EtatFinances e, List<String> mots) {
    for (final c in e.categories.values.where((c) => !c.archive)) {
      final n = c.nom.toLowerCase();
      if (mots.any(n.contains)) return c.id;
    }
    return null;
  }

  @override
  void dispose() {
    _montant.dispose();
    _frais.dispose();
    _note.dispose();
    super.dispose();
  }

  Map<String, String> _cibles(EtatFinances e) => switch (_source) {
    SourceDepense.categorie => {
      for (final c in e.categories.values)
        if (!c.archive) c.id: c.nom,
    },
    SourceDepense.engagement => {
      for (final g in e.engagements.values)
        if (g.arreteLe == null || g.reserve.estPositif)
          g.id: '${g.nom} (réservé ${gnf(g.reserve)})',
    },
    SourceDepense.coffre => {
      for (final k in e.coffres.values)
        k.id: '${k.nom} (${gnf(k.solde)})${k.aTerme ? '' : ' — verrouillé'}',
    },
  };

  Future<void> _valider() async {
    if (!_cle.currentState!.validate()) return;
    setState(() => _occupe = true);
    final note = _note.text.trim();
    final r = await envoyer(
      context,
      ref,
      SaisirDepense(
        id: _id,
        compte: _compte!,
        montant: ChampMontant.lire(_montant)!,
        frais: ChampMontant.lire(_frais)!,
        jour: _jour,
        note: note.isEmpty ? null : note,
        categorie: _source == SourceDepense.categorie ? _cible : null,
        lien: switch (_source) {
          SourceDepense.categorie => null,
          SourceDepense.engagement => LienEngagement(_cible!),
          SourceDepense.coffre => LienCoffre(_cible!),
        },
      ),
    );
    if (!mounted) return;
    setState(() => _occupe = false);
    if (r != null) {
      final depassement = r.last.donnees['depassement'] == true;
      signaler(
        context,
        depassement
            ? 'Dépense enregistrée en dépassement.'
            : 'Dépense '
                  'enregistrée.',
      );
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final e = ref.watch(etatFinancesProvider)!;
    final p = e.periodeOuverte!;
    final compte = e.comptes[_compte];
    final avecFrais =
        widget.modele != null || compte?.type == TypeCompte.mobileMoney;
    final cibles = _cibles(e);
    return PageFormulaire(
      titre: widget.modele?.libelle ?? 'Dépense',
      cle: _cle,
      action: 'Enregistrer',
      occupe: _occupe,
      onValider: _valider,
      enfants: [
        ChampMontant(controleur: _montant, libelle: 'Montant', autofocus: true),
        if (avecFrais)
          ChampMontant(
            controleur: _frais,
            libelle: 'Frais (lus sur le SMS)',
            facultatif: true,
          ),
        const SizedBox(height: 8),
        SegmentedButton<SourceDepense>(
          segments: const [
            ButtonSegment(
              value: SourceDepense.categorie,
              label: Text('Catégorie'),
            ),
            ButtonSegment(
              value: SourceDepense.engagement,
              label: Text('Engagement'),
            ),
            ButtonSegment(value: SourceDepense.coffre, label: Text('Coffre')),
          ],
          selected: {_source},
          onSelectionChanged: (s) => setState(() {
            _source = s.single;
            _cible = null;
          }),
        ),
        ChampChoix(
          libelle: switch (_source) {
            SourceDepense.categorie => 'Catégorie',
            SourceDepense.engagement => 'Engagement payé',
            SourceDepense.coffre => 'Coffre',
          },
          options: cibles,
          valeur: _cible,
          onChanged: (v) => setState(() => _cible = v),
        ),
        ChampChoix(
          libelle: 'Compte débité',
          options: _comptesActifs(e),
          valeur: _compte,
          onChanged: (v) => setState(() => _compte = v),
        ),
        ChampJour(
          valeur: _jour,
          premier: p.debut,
          dernier: aujourdhui(ref),
          onChanged: (j) => setState(() => _jour = j),
        ),
        TextFormField(
          controller: _note,
          decoration: const InputDecoration(labelText: 'Note (facultatif)'),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Transfert entre comptes (Q15) ; retrait Mobile Money
// ---------------------------------------------------------------------------

class FormulaireTransfert extends ConsumerStatefulWidget {
  const FormulaireTransfert({this.source, this.retrait = false, super.key});

  final String? source;

  /// Modèle « retrait » : du Mobile Money vers les espèces.
  final bool retrait;

  @override
  ConsumerState<FormulaireTransfert> createState() =>
      _FormulaireTransfertState();
}

class _FormulaireTransfertState extends ConsumerState<FormulaireTransfert> {
  final _cle = GlobalKey<FormState>();
  final _montant = TextEditingController();
  final _frais = TextEditingController();
  final _id = nouvelId();
  String? _source;
  String? _destination;
  late Jour _jour = aujourdhui(ref);
  bool _occupe = false;

  @override
  void initState() {
    super.initState();
    final e = ref.read(etatFinancesProvider)!;
    _source = widget.source ?? _premier(_comptesActifs(e));
    if (widget.retrait) {
      for (final c in e.comptes.values) {
        if (!c.archive && c.type == TypeCompte.especes) {
          _destination = c.id;
          break;
        }
      }
    }
  }

  @override
  void dispose() {
    _montant.dispose();
    _frais.dispose();
    super.dispose();
  }

  Future<void> _valider() async {
    if (!_cle.currentState!.validate()) return;
    setState(() => _occupe = true);
    final r = await envoyer(
      context,
      ref,
      Transferer(
        id: _id,
        source: _source!,
        destination: _destination!,
        montant: ChampMontant.lire(_montant)!,
        frais: ChampMontant.lire(_frais)!,
        jour: _jour,
      ),
    );
    if (!mounted) return;
    setState(() => _occupe = false);
    if (r != null) {
      signaler(context, 'Transfert enregistré.');
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final e = ref.watch(etatFinancesProvider)!;
    return PageFormulaire(
      titre: widget.retrait ? 'Retrait' : 'Transfert',
      cle: _cle,
      action: 'Enregistrer',
      occupe: _occupe,
      onValider: _valider,
      enfants: [
        const Text('Hors budget. Les frais comptent dans la catégorie Frais.'),
        ChampMontant(controleur: _montant, libelle: 'Montant', autofocus: true),
        ChampMontant(controleur: _frais, libelle: 'Frais', facultatif: true),
        ChampChoix(
          libelle: 'Depuis',
          options: _comptesActifs(e),
          valeur: _source,
          onChanged: (v) => setState(() => _source = v),
        ),
        ChampChoix(
          libelle: 'Vers',
          options: _comptesActifs(e, sauf: _source),
          valeur: _destination,
          onChanged: (v) => setState(() => _destination = v),
        ),
        ChampJour(
          valeur: _jour,
          premier: e.periodeOuverte!.debut,
          dernier: aujourdhui(ref),
          onChanged: (j) => setState(() => _jour = j),
        ),
      ],
    );
  }
}
