import 'package:finance_domain/finance_domain.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/mise_en_page.dart';
import 'champs.dart';
import 'ecran_principal.dart';
import 'finances.dart';
import 'libelles.dart';

/// Comptes (US-02) : créer, renommer, archiver ; solde total en GNF.
class EcranComptes extends ConsumerWidget {
  const EcranComptes({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final e = ref.watch(etatFinancesProvider)!;
    final actifs = e.comptes.values.where((c) => !c.archive).toList();
    final archives = e.comptes.values.where((c) => c.archive).toList();
    var total = Gnf.zero;
    for (final c in actifs) {
      total += c.solde;
    }
    final erreur = Theme.of(context).colorScheme.error;
    return Scaffold(
      appBar: AppBar(title: const Text('Comptes')),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.add),
        label: const Text('Nouveau compte'),
        onPressed: () => ouvrir(context, const FormulaireCompte()),
      ),
      body: ColonneLecture(
        child: ListView(
          padding: const EdgeInsets.only(bottom: 88),
          children: [
            ListTile(
              title: const Text('Solde total'),
              trailing: Text(
                gnf(total),
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            const Divider(),
            for (final c in actifs)
              ListTile(
                title: Text(c.nom),
                subtitle: Text(
                  [
                    libelleType(c.type),
                    if (c.operateur != null) c.operateur!,
                    if (c.enDecouvert) 'à découvert',
                  ].join(' · '),
                ),
                trailing: Text(
                  gnf(c.solde),
                  style: TextStyle(color: c.enDecouvert ? erreur : null),
                ),
                onTap: () => _actions(context, ref, c),
              ),
            if (archives.isNotEmpty) ...[
              const Divider(),
              for (final c in archives)
                ListTile(
                  enabled: false,
                  title: Text('${c.nom} (archivé)'),
                  trailing: Text(gnf(c.solde)),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _actions(BuildContext context, WidgetRef ref, Compte c) =>
      showModalBottomSheet<void>(
        context: context,
        builder: (s) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.edit_outlined),
                title: const Text('Renommer'),
                onTap: () async {
                  Navigator.pop(s);
                  final nom = await _demanderNom(context, c.nom);
                  if (nom != null && context.mounted) {
                    await envoyer(context, ref, RenommerCompte(c.id, nom));
                  }
                },
              ),
              ListTile(
                leading: const Icon(Icons.archive_outlined),
                title: const Text('Archiver'),
                subtitle: const Text('Il reste dans l’historique.'),
                onTap: () async {
                  Navigator.pop(s);
                  await envoyer(context, ref, ArchiverCompte(c.id));
                },
              ),
            ],
          ),
        ),
      );

  Future<String?> _demanderNom(BuildContext context, String actuel) async {
    final c = TextEditingController(text: actuel);
    final nom = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Renommer le compte'),
        content: TextField(controller: c, autofocus: true),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, c.text),
            child: const Text('Renommer'),
          ),
        ],
      ),
    );
    return nom;
  }
}

const operateursMobileMoney = ['Orange Money', 'MTN MoMo'];

class FormulaireCompte extends ConsumerStatefulWidget {
  const FormulaireCompte({super.key});

  @override
  ConsumerState<FormulaireCompte> createState() => _FormulaireCompteState();
}

class _FormulaireCompteState extends ConsumerState<FormulaireCompte> {
  final _cle = GlobalKey<FormState>();
  final _nom = TextEditingController();
  final _solde = TextEditingController();
  TypeCompte _type = TypeCompte.especes;
  String? _operateur = operateursMobileMoney.first;

  @override
  void dispose() {
    _nom.dispose();
    _solde.dispose();
    super.dispose();
  }

  Future<void> _valider() async {
    if (!_cle.currentState!.validate()) return;
    final r = await envoyer(
      context,
      ref,
      OuvrirCompte(
        id: nouvelId(),
        nom: _nom.text.trim().isEmpty && _type == TypeCompte.mobileMoney
            ? _operateur!
            : _nom.text,
        type: _type,
        soldeInitial: ChampMontant.lire(_solde)!,
        operateur: _type == TypeCompte.mobileMoney ? _operateur : null,
      ),
    );
    if (r != null && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => PageFormulaire(
    titre: 'Nouveau compte',
    cle: _cle,
    action: 'Ouvrir',
    onValider: _valider,
    enfants: [
      SegmentedButton<TypeCompte>(
        segments: [
          for (final t in TypeCompte.values)
            ButtonSegment(value: t, label: Text(libelleType(t))),
        ],
        selected: {_type},
        onSelectionChanged: (s) => setState(() => _type = s.single),
      ),
      if (_type == TypeCompte.mobileMoney)
        ChampChoix(
          libelle: 'Opérateur',
          options: {for (final o in operateursMobileMoney) o: o},
          valeur: _operateur,
          onChanged: (v) => setState(() => _operateur = v),
        ),
      TextFormField(
        controller: _nom,
        decoration: InputDecoration(
          labelText: _type == TypeCompte.mobileMoney
              ? 'Nom (facultatif)'
              : 'Nom',
        ),
        validator: (t) =>
            _type != TypeCompte.mobileMoney && (t ?? '').trim().isEmpty
            ? CodeRefus.nomVide.libelle
            : null,
      ),
      ChampMontant(
        controleur: _solde,
        libelle: 'Solde de départ',
        facultatif: true,
      ),
    ],
  );
}
