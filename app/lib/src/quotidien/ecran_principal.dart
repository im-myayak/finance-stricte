import 'package:finance_domain/finance_domain.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../plateforme/cablage.dart' as plateforme;
import '../session.dart';
import '../widgets/mise_en_page.dart';
import 'finances.dart';
import 'formulaires_operations.dart';
import 'libelles.dart';
import 'onglet_budget.dart';
import 'onglet_coffres.dart';
import 'onglet_journal.dart';
import 'onglet_plus.dart';
import 'ecran_engagements.dart';
import 'ecran_rapports.dart';
import 'suivi.dart';

/// Écrans du quotidien (lot 4) : accueil, journal, budget, coffres, plus.
class EcranPrincipal extends ConsumerStatefulWidget {
  const EcranPrincipal({super.key});

  @override
  ConsumerState<EcranPrincipal> createState() => _EcranPrincipalState();
}

class _EcranPrincipalState extends ConsumerState<EcranPrincipal> {
  int _onglet = 0;

  static const _destinations = [
    Destination(
      libelle: 'Accueil',
      icone: Icons.home_outlined,
      iconeActive: Icons.home,
    ),
    Destination(
      libelle: 'Journal',
      icone: Icons.receipt_long_outlined,
      iconeActive: Icons.receipt_long,
    ),
    Destination(
      libelle: 'Budget',
      icone: Icons.pie_chart_outline,
      iconeActive: Icons.pie_chart,
    ),
    Destination(
      libelle: 'Coffres',
      icone: Icons.savings_outlined,
      iconeActive: Icons.savings,
    ),
    Destination(
      libelle: 'Plus',
      icone: Icons.more_horiz,
      iconeActive: Icons.more_horiz,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final etat = ref.watch(etatFinancesProvider);
    // US-08 : rappels replanifiés à chaque révision.
    ref.watch(synchroRappelsProvider);
    final appBar = AppBar(
      title: Text(
        etat?.configure == true
            ? _destinations[_onglet].libelle
            : 'Finance stricte',
      ),
      actions: [
        IconButton(
          tooltip: 'Verrouiller',
          icon: const Icon(Icons.lock_outline),
          onPressed: () => ref.read(sessionProvider.notifier).verrouiller(),
        ),
      ],
    );
    if (etat == null) {
      return Scaffold(
        appBar: appBar,
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    if (!etat.configure) {
      return Scaffold(appBar: appBar, body: const _PremiersReglages());
    }
    return CadreAdaptatif(
      appBar: appBar,
      destinations: _destinations,
      selection: _onglet,
      onSelection: (i) => setState(() => _onglet = i),
      body: switch (_onglet) {
        0 => OngletAccueil(etat: etat),
        1 => OngletJournal(etat: etat),
        2 => OngletBudget(etat: etat),
        3 => OngletCoffres(etat: etat),
        _ => OngletPlus(etat: etat),
      },
    );
  }
}

/// Configuration initiale : jour de paie (Q5) et épargne minimale des
/// revenus hors salaire (Q3 bis, 20 % par défaut, jamais 0).
class _PremiersReglages extends ConsumerStatefulWidget {
  const _PremiersReglages();

  @override
  ConsumerState<_PremiersReglages> createState() => _PremiersReglagesState();
}

class _PremiersReglagesState extends ConsumerState<_PremiersReglages> {
  final _cle = GlobalKey<FormState>();
  final _jour = TextEditingController(text: '25');
  final _minimum = TextEditingController(text: '20');

  @override
  void dispose() {
    _jour.dispose();
    _minimum.dispose();
    super.dispose();
  }

  Future<void> _valider() async {
    if (!_cle.currentState!.validate()) return;
    await envoyer(
      context,
      ref,
      Configurer(
        jourDePaie: int.parse(_jour.text),
        minimumEpargnePct: int.parse(_minimum.text),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ColonneLecture(
    largeurMax: LargeurContenu.formulaire,
    child: Form(
      key: _cle,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            'Premiers réglages',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 8),
          const Text(
            'Le mois budgétaire va d’une paie à la suivante. L’épargne '
            'minimale s’applique aux revenus hors salaire ; elle ne peut pas '
            'descendre à 0.',
          ),
          TextFormField(
            controller: _jour,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: const InputDecoration(
              labelText: 'Jour de paie (1 à 31)',
            ),
            validator: (t) {
              final v = int.tryParse(t ?? '');
              return v == null || v < 1 || v > 31 ? 'Entre 1 et 31.' : null;
            },
          ),
          TextFormField(
            controller: _minimum,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: const InputDecoration(
              labelText: 'Épargne minimale des autres revenus',
              suffixText: '%',
            ),
            validator: (t) {
              final v = int.tryParse(t ?? '');
              return v == null || v < 1 || v > 100 ? 'Entre 1 et 100.' : null;
            },
          ),
          const SizedBox(height: 16),
          FilledButton(onPressed: _valider, child: const Text('Commencer')),
        ],
      ),
    ),
  );
}

class OngletAccueil extends ConsumerWidget {
  const OngletAccueil({required this.etat, super.key});

  final EtatFinances etat;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = etat.periodeOuverte!;
    final texte = Theme.of(context).textTheme;
    final jour = aujourdhui(ref);
    final comptes = etat.comptes.values.where((c) => !c.archive).toList();
    final alertes = [
      for (final c in etat.categories.values.where((c) => !c.archive))
        if (_part(etat.depenseCategorie(c.id, p), c.plafondPour(p)) >= 80) c,
    ];
    final echus = [
      for (final k in etat.coffres.values)
        if (k.echeanceDepassee(jour, horlogeFiable: true)) k,
    ];
    // US-08 : échéances en retard, du jour ou du lendemain.
    final demain = jour.ajouterJours(1);
    final echeances = [
      for (final g in etat.engagements.values)
        if (statutEcheances(g, jour) case final s
            when s.etat == EtatEcheance.enRetard ||
                s.etat == EtatEcheance.aPayerAujourdhui ||
                (s.prochaine == demain && s.etat != EtatEcheance.termine))
          (g, s),
    ];
    final aFaire = <String>[
      if (comptes.isEmpty) 'Ouvrez un compte (Plus › Comptes).',
      if (etat.coffres.isEmpty) 'Créez un coffre d’épargne (Coffres).',
      if (etat.coffreFinDePeriode == null)
        'Choisissez le coffre de fin de période (Coffres).',
      if (etat.categories.isEmpty) 'Créez vos catégories de budget (Budget).',
    ];
    var total = Gnf.zero;
    for (final c in comptes) {
      total += c.solde;
    }
    return ColonneLecture(
      child: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          if (plateforme.surLeWeb) const AvertissementWeb(),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Disponible à dépenser', style: texte.titleMedium),
                  Text(gnf(etat.disponible(p)), style: texte.headlineMedium),
                  Text(formaterPeriode(p)),
                  if (etat.totalArrieres.estPositif)
                    Text(
                      'Dus reportés au prochain revenu : '
                      '${gnf(etat.totalArrieres)}',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (aFaire.isNotEmpty)
            Card(
              child: ListTile(
                leading: const Icon(Icons.checklist),
                title: const Text('Avant le premier revenu'),
                subtitle: Text(aFaire.join('\n')),
              ),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  icon: const Icon(Icons.add),
                  label: const Text('Revenu'),
                  onPressed: () => ouvrir(context, const FormulaireRevenu()),
                ),
                FilledButton.icon(
                  icon: const Icon(Icons.remove),
                  label: const Text('Dépense'),
                  onPressed: () => ouvrir(context, const FormulaireDepense()),
                ),
                OutlinedButton.icon(
                  icon: const Icon(Icons.phone_android),
                  label: const Text('Mobile Money'),
                  onPressed: () => choisirModeleMobileMoney(context),
                ),
                OutlinedButton.icon(
                  icon: const Icon(Icons.swap_horiz),
                  label: const Text('Transfert'),
                  onPressed: () => ouvrir(context, const FormulaireTransfert()),
                ),
                OutlinedButton.icon(
                  icon: const Icon(Icons.bar_chart),
                  label: const Text('Bilan du mois'),
                  onPressed: () => ouvrir(context, const EcranRapports()),
                ),
              ],
            ),
          ),
          for (final (g, s) in echeances)
            Card(
              child: ListTile(
                leading: Icon(
                  s.etat == EtatEcheance.enRetard
                      ? Icons.error_outline
                      : Icons.event,
                  color: s.etat == EtatEcheance.enRetard
                      ? Theme.of(context).colorScheme.error
                      : null,
                ),
                title: Text(
                  s.prochaine == demain && s.etat != EtatEcheance.enRetard
                      ? 'Demain : ${g.nom}'
                      : g.nom,
                ),
                subtitle: Text(
                  s.prochaine == demain && s.etat != EtatEcheance.enRetard
                      ? '${gnf(g.montant)} à payer le '
                            '${formaterJour(s.prochaine!)}'
                      : libelleStatut(s),
                ),
                onTap: () => ouvrir(context, const EcranEngagements()),
              ),
            ),
          for (final k in echus)
            Card(
              child: ListTile(
                leading: const Icon(Icons.event_busy),
                title: Text('Échéance passée : ${k.nom}'),
                subtitle: const Text('Prolongez ou libérez ce coffre.'),
              ),
            ),
          for (final c in alertes)
            Card(
              child: ListTile(
                leading: Icon(
                  Icons.warning_amber,
                  color: Theme.of(context).colorScheme.error,
                ),
                title: Text(
                  '${c.nom} : '
                  '${_part(etat.depenseCategorie(c.id, p), c.plafondPour(p))}'
                  ' % du plafond',
                ),
              ),
            ),
          ListTile(
            title: const Text('Total des comptes'),
            trailing: Text(gnf(total), style: texte.titleMedium),
          ),
          for (final c in comptes)
            ListTile(
              dense: true,
              title: Text(c.nom),
              subtitle: Text(libelleType(c.type)),
              trailing: Text(
                gnf(c.solde),
                style: TextStyle(
                  color: c.enDecouvert
                      ? Theme.of(context).colorScheme.error
                      : null,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Part de [depense] dans [plafond], en % entier (US-05 : alerte à 80 %).
int _part(Gnf depense, Gnf plafond) => partPlafond(depense, plafond);

int partPlafond(Gnf depense, Gnf plafond) {
  if (!plafond.estPositif) return depense.estPositif ? 100 : 0;
  return (BigInt.from(depense.valeur) *
          BigInt.from(100) ~/
          BigInt.from(plafond.valeur))
      .toInt();
}

Future<void> ouvrir(BuildContext context, Widget page) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
