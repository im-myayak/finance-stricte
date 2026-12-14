import 'package:finance_domain/finance_domain.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/mise_en_page.dart';
import 'champs.dart';
import 'ecran_principal.dart';
import 'finances.dart';
import 'libelles.dart';

/// Coffres (US-06, US-07, R3) : progression, verrou, déblocage R4.
class OngletCoffres extends ConsumerWidget {
  const OngletCoffres({required this.etat, super.key});

  final EtatFinances etat;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final jour = aujourdhui(ref);
    return ColonneLecture(
      child: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          for (final k in etat.coffres.values)
            Card(
              child: ListTile(
                leading: Icon(
                  k.aTerme ? Icons.lock_open : Icons.lock,
                  semanticLabel: k.aTerme ? 'À terme' : 'Verrouillé',
                ),
                title: Text(k.nom),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 6),
                    LinearProgressIndicator(
                      value:
                          partPlafond(k.solde, k.objectif).clamp(0, 100) / 100,
                      minHeight: 8,
                      semanticsLabel: 'Progression ${k.nom}',
                      semanticsValue: '${partPlafond(k.solde, k.objectif)} %',
                    ),
                    const SizedBox(height: 6),
                    Text('${gnf(k.solde)} sur ${gnf(k.objectif)}'),
                    Text(
                      '${gnf(k.versementMensuel)} par mois, échéance le '
                      '${formaterJour(k.echeance)}',
                    ),
                    Text(_statut(k, jour)),
                    if (etat.coffreFinDePeriode == k.id)
                      const Text('Reçoit le disponible non dépensé.'),
                  ],
                ),
                onTap: () => _actions(context, ref, k, jour),
              ),
            ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            icon: const Icon(Icons.add),
            label: const Text('Nouveau coffre'),
            onPressed: () => ouvrir(context, const FormulaireCoffre()),
          ),
        ],
      ),
    );
  }

  String _statut(Coffre k, Jour jour) {
    if (k.libere) return 'Libéré : l’argent sort par une dépense liée.';
    if (k.objectifAtteint) return 'Objectif atteint.';
    if (k.echeanceDepassee(jour, horlogeFiable: true)) {
      return 'Échéance passée : prolongez ou libérez.';
    }
    return 'Verrouillé jusqu’à l’échéance ou l’objectif.';
  }

  Future<void> _actions(
    BuildContext context,
    WidgetRef ref,
    Coffre k,
    Jour jour,
  ) => showModalBottomSheet<void>(
    context: context,
    builder: (s) {
      void action(Future<void> Function() f) {
        Navigator.pop(s);
        f();
      }

      return SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!k.aTerme) ...[
                ListTile(
                  leading: const Icon(Icons.savings_outlined),
                  title: const Text('Verser depuis le disponible'),
                  onTap: () => action(
                    () => _montant(
                      context,
                      ref,
                      'Verser dans « ${k.nom} »',
                      (m) => VerserDansCoffre(
                        id: nouvelId(),
                        coffre: k.id,
                        montant: m,
                      ),
                    ),
                  ),
                ),
                ListTile(
                  leading: const Icon(Icons.lock_open),
                  title: const Text('Débloquer de l’argent'),
                  subtitle: const Text(
                    'Personne de confiance ou urgence, motif obligatoire.',
                  ),
                  onTap: () => action(
                    () => _montant(
                      context,
                      ref,
                      'Débloquer de « ${k.nom} »',
                      (m) => DebloquerCoffre(
                        id: nouvelId(),
                        coffre: k.id,
                        montant: m,
                      ),
                    ),
                  ),
                ),
                ListTile(
                  leading: const Icon(Icons.edit_outlined),
                  title: const Text('Modifier'),
                  subtitle: const Text(
                    'Plus strict : libre. Moins strict : personne de '
                    'confiance.',
                  ),
                  onTap: () => action(
                    () => ouvrir(context, FormulaireCoffre(coffre: k)),
                  ),
                ),
                if (etat.coffreFinDePeriode != k.id)
                  ListTile(
                    leading: const Icon(Icons.flag_outlined),
                    title: const Text('Coffre de fin de période'),
                    subtitle: const Text(
                      'Reçoit le disponible non dépensé à chaque clôture.',
                    ),
                    onTap: () => action(
                      () => envoyer(
                        context,
                        ref,
                        ChoisirCoffreFinDePeriode(k.id),
                      ),
                    ),
                  ),
              ],
              if (k.echeanceDepassee(jour, horlogeFiable: true)) ...[
                ListTile(
                  leading: const Icon(Icons.update),
                  title: const Text('Prolonger'),
                  onTap: () => action(() => _prolonger(context, ref, k, jour)),
                ),
                ListTile(
                  leading: const Icon(Icons.done_all),
                  title: const Text('Libérer'),
                  subtitle: const Text(
                    'L’argent ne sortira que par une dépense liée au coffre.',
                  ),
                  onTap: () =>
                      action(() => envoyer(context, ref, LibererCoffre(k.id))),
                ),
              ],
              if (k.aTerme)
                const ListTile(
                  leading: Icon(Icons.info_outline),
                  title: Text('Pour utiliser cet argent : Dépense › Coffre.'),
                ),
            ],
          ),
        ),
      );
    },
  );

  Future<void> _montant(
    BuildContext context,
    WidgetRef ref,
    String titre,
    Commande Function(Gnf) commande,
  ) async {
    final c = TextEditingController();
    final cle = GlobalKey<FormState>();
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(titre),
        content: Form(
          key: cle,
          child: ChampMontant(
            controleur: c,
            libelle: 'Montant',
            autofocus: true,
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
    );
    final m = ChampMontant.lire(c);
    if (ok != true || m == null || !context.mounted) return;
    final r = await envoyer(context, ref, commande(m));
    if (r != null && context.mounted) signaler(context, 'C’est enregistré.');
  }

  Future<void> _prolonger(
    BuildContext context,
    WidgetRef ref,
    Coffre k,
    Jour jour,
  ) async {
    final d = await showDatePicker(
      context: context,
      initialDate: DateTime(jour.annee + 1, jour.mois, 1),
      firstDate: DateTime(jour.annee, jour.mois, jour.jour + 1),
      lastDate: DateTime(jour.annee + 50),
      helpText: 'Nouvelle échéance',
    );
    if (d == null || !context.mounted) return;
    await envoyer(
      context,
      ref,
      ProlongerCoffre(k.id, Jour(d.year, d.month, d.day)),
    );
  }
}

/// Création (US-06) ou modification (Q7) d'un coffre.
class FormulaireCoffre extends ConsumerStatefulWidget {
  const FormulaireCoffre({this.coffre, super.key});

  final Coffre? coffre;

  @override
  ConsumerState<FormulaireCoffre> createState() => _FormulaireCoffreState();
}

class _FormulaireCoffreState extends ConsumerState<FormulaireCoffre> {
  final _cle = GlobalKey<FormState>();
  final _nom = TextEditingController();
  final _objectif = TextEditingController();
  final _versement = TextEditingController();
  late Jour _echeance;

  @override
  void initState() {
    super.initState();
    final k = widget.coffre;
    final j = aujourdhui(ref);
    _echeance = k?.echeance ?? Jour.borne(j.annee + 1, j.mois, j.jour);
    if (k != null) {
      _nom.text = k.nom;
      _objectif.text = formaterGnf(k.objectif, avecUnite: false);
      _versement.text = formaterGnf(k.versementMensuel, avecUnite: false);
    }
  }

  @override
  void dispose() {
    _nom.dispose();
    _objectif.dispose();
    _versement.dispose();
    super.dispose();
  }

  void _calculer() {
    final objectif = analyserMontantGnf(_objectif.text);
    if (objectif == null || !objectif.estPositif) return;
    final v = versementMensuelCalcule(
      objectif: objectif,
      deja: widget.coffre?.solde ?? Gnf.zero,
      depuis: aujourdhui(ref),
      echeance: _echeance,
    );
    setState(() => _versement.text = formaterGnf(v, avecUnite: false));
  }

  Future<void> _valider() async {
    if (!_cle.currentState!.validate()) return;
    final k = widget.coffre;
    final objectif = ChampMontant.lire(_objectif)!;
    final versement = ChampMontant.lire(_versement)!;
    final r = await envoyer(
      context,
      ref,
      k == null
          ? CreerCoffre(
              id: nouvelId(),
              nom: _nom.text,
              objectif: objectif,
              echeance: _echeance,
              versementMensuel: versement,
            )
          : ModifierCoffre(
              id: k.id,
              objectif: objectif,
              echeance: _echeance,
              versementMensuel: versement,
            ),
    );
    if (r != null && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final j = aujourdhui(ref);
    final modification = widget.coffre != null;
    return PageFormulaire(
      titre: modification ? 'Modifier le coffre' : 'Nouveau coffre',
      cle: _cle,
      action: modification ? 'Modifier' : 'Créer',
      onValider: _valider,
      enfants: [
        TextFormField(
          controller: _nom,
          enabled: !modification,
          decoration: const InputDecoration(labelText: 'Nom (ex. Moto MT-07)'),
          validator: (t) =>
              (t ?? '').trim().isEmpty ? CodeRefus.nomVide.libelle : null,
        ),
        ChampMontant(controleur: _objectif, libelle: 'Objectif'),
        ChampJour(
          libelle: 'Échéance',
          valeur: _echeance,
          premier: j.ajouterJours(1),
          dernier: Jour(j.annee + 50, 12, 31),
          onChanged: (v) => setState(() => _echeance = v),
        ),
        ChampMontant(controleur: _versement, libelle: 'Versement mensuel'),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            icon: const Icon(Icons.calculate_outlined),
            label: const Text('Calculer le versement'),
            onPressed: _calculer,
          ),
        ),
        const Text(
          'L’argent versé est verrouillé jusqu’à l’échéance ou l’objectif. '
          'Il reste sur vos comptes mais ne compte plus comme disponible.',
        ),
      ],
    );
  }
}
