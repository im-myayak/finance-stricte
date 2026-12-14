import 'package:finance_domain/finance_domain.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/mise_en_page.dart';
import 'champs.dart';
import 'ecran_principal.dart';
import 'finances.dart';
import 'libelles.dart';

/// Budget (US-05) : plafond par catégorie, jauge, alerte à 80 %.
class OngletBudget extends ConsumerWidget {
  const OngletBudget({required this.etat, super.key});

  final EtatFinances etat;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = etat.periodeOuverte!;
    final categories = etat.categories.values.where((c) => !c.archive);
    final couleurs = Theme.of(context).colorScheme;
    return ColonneLecture(
      child: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          Text(formaterPeriode(p)),
          const SizedBox(height: 8),
          for (final c in categories)
            Builder(
              builder: (context) {
                final depense = etat.depenseCategorie(c.id, p);
                final plafond = c.plafondPour(p);
                final part = partPlafond(depense, plafond);
                final couleur = part >= 100
                    ? couleurs.error
                    : part >= 80
                    ? Colors.orange.shade800
                    : couleurs.primary;
                final (effet, prochain) = c.plafonds.last;
                return Card(
                  child: ListTile(
                    title: Text(c.frais ? '${c.nom} (frais)' : c.nom),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 6),
                        LinearProgressIndicator(
                          value: part >= 100 ? 1 : part / 100,
                          color: couleur,
                          minHeight: 8,
                          semanticsLabel: 'Jauge ${c.nom}',
                          semanticsValue: '${part > 100 ? 100 : part} %',
                        ),
                        const SizedBox(height: 6),
                        Text('${gnf(depense)} sur ${gnf(plafond)} ($part %)'),
                        if (part >= 80)
                          Text(
                            part >= 100
                                ? 'Plafond atteint : toute dépense passe par '
                                      'un déblocage.'
                                : 'Alerte : 80 % du plafond dépassés.',
                            style: TextStyle(color: couleur),
                          ),
                        if (effet >= p.fin)
                          Text(
                            'Plafond de ${gnf(prochain)} à partir du '
                            '${formaterJour(effet)}.',
                          ),
                      ],
                    ),
                    onTap: () => _actions(context, ref, c, plafond),
                  ),
                );
              },
            ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            icon: const Icon(Icons.add),
            label: const Text('Nouvelle catégorie'),
            onPressed: () => ouvrir(context, const FormulaireCategorie()),
          ),
        ],
      ),
    );
  }

  Future<void> _actions(
    BuildContext context,
    WidgetRef ref,
    Categorie c,
    Gnf actuel,
  ) => showModalBottomSheet<void>(
    context: context,
    builder: (s) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.tune),
            title: const Text('Modifier le plafond'),
            onTap: () {
              Navigator.pop(s);
              _modifierPlafond(context, ref, c, actuel);
            },
          ),
          ListTile(
            leading: const Icon(Icons.archive_outlined),
            title: const Text('Archiver la catégorie'),
            onTap: () async {
              Navigator.pop(s);
              await envoyer(context, ref, ArchiverCategorie(c.id));
            },
          ),
        ],
      ),
    ),
  );

  /// Q6 : baisse immédiate ; hausse à la période suivante, ou tout de suite
  /// par un déblocage R4.
  Future<void> _modifierPlafond(
    BuildContext context,
    WidgetRef ref,
    Categorie c,
    Gnf actuel,
  ) async {
    final montant = TextEditingController(
      text: formaterGnf(actuel, avecUnite: false),
    );
    final cle = GlobalKey<FormState>();
    var immediat = false;
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => StatefulBuilder(
        builder: (d, majEtat) => AlertDialog(
          title: Text('Plafond « ${c.nom} »'),
          content: Form(
            key: cle,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ChampMontant(
                  controleur: montant,
                  libelle: 'Nouveau plafond',
                  facultatif: true,
                ),
                const SizedBox(height: 8),
                const Text(
                  'Une baisse s’applique tout de suite. Une hausse prend '
                  'effet à la prochaine période, sauf déblocage.',
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: immediat,
                  onChanged: (v) => majEtat(() => immediat = v ?? false),
                  title: const Text('Hausse immédiate (déblocage)'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(d, false),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: () {
                if (cle.currentState!.validate()) Navigator.pop(d, true);
              },
              child: const Text('Valider'),
            ),
          ],
        ),
      ),
    );
    final valeur = ChampMontant.lire(montant);
    if (ok != true || valeur == null || !context.mounted) return;
    final r = await envoyer(
      context,
      ref,
      ModifierPlafond(c.id, valeur, immediat: immediat),
    );
    if (r != null && context.mounted) {
      final effet = Jour.iso(r.last.donnees['effet']! as String);
      signaler(
        context,
        'Plafond de ${gnf(valeur)} à partir du ${formaterJour(effet)}.',
      );
    }
  }
}

class FormulaireCategorie extends ConsumerStatefulWidget {
  const FormulaireCategorie({super.key});

  @override
  ConsumerState<FormulaireCategorie> createState() =>
      _FormulaireCategorieState();
}

class _FormulaireCategorieState extends ConsumerState<FormulaireCategorie> {
  final _cle = GlobalKey<FormState>();
  final _nom = TextEditingController();
  final _plafond = TextEditingController();
  bool _frais = false;

  @override
  void dispose() {
    _nom.dispose();
    _plafond.dispose();
    super.dispose();
  }

  Future<void> _valider() async {
    if (!_cle.currentState!.validate()) return;
    final r = await envoyer(
      context,
      ref,
      CreerCategorie(
        id: nouvelId(),
        nom: _nom.text,
        plafond: ChampMontant.lire(_plafond)!,
        frais: _frais,
      ),
    );
    if (r != null && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final e = ref.watch(etatFinancesProvider)!;
    return PageFormulaire(
      titre: 'Nouvelle catégorie',
      cle: _cle,
      action: 'Créer',
      onValider: _valider,
      enfants: [
        TextFormField(
          controller: _nom,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Nom'),
          validator: (t) =>
              (t ?? '').trim().isEmpty ? CodeRefus.nomVide.libelle : null,
        ),
        ChampMontant(
          controleur: _plafond,
          libelle: 'Plafond par période',
          facultatif: true,
        ),
        if (e.categorieFrais == null)
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            value: _frais,
            onChanged: (v) => setState(() => _frais = v ?? false),
            title: const Text('Catégorie des frais'),
            subtitle: const Text(
              'Reçoit les frais Mobile Money et de transfert.',
            ),
          ),
      ],
    );
  }
}
