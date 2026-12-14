import 'dart:typed_data';

import 'package:finance_data/finance_data.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../fournisseurs.dart';
import '../session.dart';
import '../widgets/dates.dart';
import 'ecran_creation_pin.dart';
import '../widgets/mise_en_page.dart';

/// Restauration d'une sauvegarde (US-10, Q17).
class EcranRestauration extends ConsumerStatefulWidget {
  const EcranRestauration({this.premierLancement = false, super.key});

  /// Pas encore de PIN : on le crée juste après.
  final bool premierLancement;

  @override
  ConsumerState<EcranRestauration> createState() => _EcranRestaurationState();
}

class _EcranRestaurationState extends ConsumerState<EcranRestauration> {
  final _motDePasse = TextEditingController();
  Uint8List? _fichier;
  SauvegardeVerifiee? _verifiee;
  String? _message;
  bool _occupe = false;

  @override
  void dispose() {
    _motDePasse.dispose();
    super.dispose();
  }

  Future<void> _choisir() async {
    final f = await ref.read(selecteurFichiersProvider).choisir();
    if (!mounted || f == null) return;
    setState(() {
      _fichier = f;
      _verifiee = null;
      _message = null;
    });
  }

  Future<void> _verifier() async {
    setState(() {
      _occupe = true;
      _message = null;
    });
    String? message;
    SauvegardeVerifiee? s;
    try {
      s = await ref
          .read(serviceSauvegardeProvider)
          .lire(_fichier!, _motDePasse.text);
    } on MotDePasseIncorrect {
      message = 'Mot de passe incorrect, ou fichier modifié.';
    } on SauvegardeIllisible {
      message = 'Ce fichier n’est pas une sauvegarde Finance stricte.';
    } on SauvegardeCorrompue {
      message = 'Sauvegarde altérée : restauration refusée.';
    }
    if (!mounted) return;
    setState(() {
      _occupe = false;
      _verifiee = s;
      _message = message;
    });
  }

  Future<void> _restaurer() async {
    setState(() => _occupe = true);
    try {
      await ref.read(sessionProvider.notifier).restaurer(_verifiee!);
    } on Exception {
      // Les données actuelles sont intactes tant que l'échange n'a pas eu
      // lieu ; message générique, sans détail technique.
      if (mounted) {
        setState(() {
          _occupe = false;
          _message = 'Restauration impossible. Vos données sont inchangées.';
        });
      }
      return;
    }
    _motDePasse.clear();
    if (!mounted) return;
    if (widget.premierLancement) {
      await Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(builder: (_) => const EcranCreationPin()),
      );
      return;
    }
    Navigator.of(context).popUntil((r) => r.isFirst);
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Sauvegarde restaurée.')));
  }

  @override
  Widget build(BuildContext context) {
    final s = _verifiee;
    return Scaffold(
      appBar: AppBar(title: const Text('Restaurer une sauvegarde')),
      body: ColonneLecture(
        largeurMax: LargeurContenu.formulaire,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            OutlinedButton.icon(
              onPressed: _occupe ? null : _choisir,
              icon: const Icon(Icons.folder_open),
              label: Text(
                _fichier == null ? 'Choisir le fichier' : 'Fichier choisi',
              ),
            ),
            const SizedBox(height: 12),
            if (_fichier != null && s == null) ...[
              TextField(
                controller: _motDePasse,
                obscureText: true,
                autocorrect: false,
                enableSuggestions: false,
                decoration: const InputDecoration(
                  labelText: 'Mot de passe de la sauvegarde',
                ),
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: _occupe ? null : _verifier,
                child: const Text('Vérifier la sauvegarde'),
              ),
            ],
            if (_occupe) const LinearProgressIndicator(),
            if (_message != null)
              Text(
                _message!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            if (s != null) ...[
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Sauvegarde intègre'),
                      Text('Créée le ${formaterDateHeure(s.creeLe)}'),
                      Text('${s.nombreOperations} opérations au journal'),
                      if (s.derniereOperation != null)
                        Text(
                          'Dernière opération : '
                          '${formaterDateHeure(s.derniereOperation!)}',
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Les données actuelles de cet appareil seront remplacées. Les '
                'déblocages d’urgence déjà utilisés et les codes de confiance '
                'déjà servis restent comptés, même s’ils sont postérieurs à la '
                'sauvegarde.',
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: _occupe ? null : _restaurer,
                child: const Text('Restaurer'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
