import 'package:finance_domain/finance_domain.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../fournisseurs.dart';
import '../session.dart';
import 'ecran_creation_pin.dart';
import '../widgets/mise_en_page.dart';

/// Code oublié (Q16) : code de la personne de confiance si elle existe,
/// sinon effacement puis restauration d'une sauvegarde.
class EcranCodeOublie extends ConsumerStatefulWidget {
  const EcranCodeOublie({super.key});

  @override
  ConsumerState<EcranCodeOublie> createState() => _EcranCodeOublieState();
}

class _EcranCodeOublieState extends ConsumerState<EcranCodeOublie> {
  final _code = TextEditingController();
  String? _message;
  bool _occupe = false;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _valider(MoteurRegles moteur) async {
    setState(() {
      _occupe = true;
      _message = null;
    });
    final r = await moteur.executer(ReinitialiserPin(_code.text.trim()));
    if (!mounted) return;
    setState(() => _occupe = false);
    switch (r) {
      case Execute(:final entrees):
        _code.clear();
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => EcranCreationPin(preuve: entrees.single),
          ),
        );
      case Refuse(:final refus):
        setState(() => _message = refus.code.libelle);
      case DeblocageNecessaire():
        setState(() => _message = 'Opération impossible.');
    }
  }

  Future<void> _effacer() async {
    final saisie = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Effacer toutes les données ?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Toutes les opérations de cet appareil seront supprimées. '
              'Vous pourrez ensuite restaurer une sauvegarde. Le quota '
              'd’urgence déjà utilisé reste compté.\n\n'
              'Tapez EFFACER pour confirmer.',
            ),
            TextField(
              controller: saisie,
              autocorrect: false,
              enableSuggestions: false,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, saisie.text.trim() == 'EFFACER'),
            child: const Text('Effacer'),
          ),
        ],
      ),
    );
    saisie.dispose();
    if (ok != true || !mounted) return;
    Navigator.of(context).popUntil((r) => r.isFirst);
    await ref.read(sessionProvider.notifier).effacerTout();
  }

  @override
  Widget build(BuildContext context) {
    final moteur = ref.watch(moteurProvider);
    final pret = moteur.value;
    final active = pret?.etat.personneActive(
      Jour.depuisInstant(DateTime.now().toUtc()),
    );
    return Scaffold(
      appBar: AppBar(title: const Text('Code oublié')),
      body: ColonneLecture(
        largeurMax: LargeurContenu.formulaire,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (moteur.isLoading) const LinearProgressIndicator(),
            if (active != null && pret != null) ...[
              Text(
                'Demandez à ${active.nom} le code affiché par son application '
                'd’authentification.',
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _code,
                keyboardType: TextInputType.number,
                maxLength: 6,
                autocorrect: false,
                enableSuggestions: false,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(
                  labelText: 'Code de la personne de confiance',
                ),
              ),
              if (_message != null)
                Text(
                  _message!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              const SizedBox(height: 8),
              FilledButton(
                onPressed: _occupe ? null : () => _valider(pret),
                child: const Text('Valider'),
              ),
              const Divider(height: 48),
            ],
            if (!moteur.isLoading && active == null)
              const Text(
                'Aucune personne de confiance n’est désignée : le code ne peut '
                'pas être réinitialisé. Seule solution : effacer les données, '
                'puis restaurer une sauvegarde.',
              ),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: _effacer,
              child: const Text('Effacer les données'),
            ),
          ],
        ),
      ),
    );
  }
}
