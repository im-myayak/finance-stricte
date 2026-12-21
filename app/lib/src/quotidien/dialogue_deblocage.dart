import 'package:finance_domain/finance_domain.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'libelles.dart';

/// Déblocage R4 : personne de confiance (code à usage unique) ou urgence
/// (1 par trimestre civil, dans les limites Q10). Motif obligatoire.
///
/// Renvoie la voie choisie, ou `null` si l'utilisateur renonce.
Future<Deblocage?> demanderDeblocage(
  BuildContext context, {
  required List<Besoin> besoins,
  required bool urgencePossible,
  bool appareilCompromis = false,
  required String? personne,
  required EtatFinances etat,
}) => showDialog<Deblocage>(
  context: context,
  builder: (_) => _DialogueDeblocage(
    besoins: besoins,
    urgencePossible: urgencePossible,
    appareilCompromis: appareilCompromis,
    personne: personne,
    etat: etat,
  ),
);

/// Q21 : affiché quand la sonde root / jailbreak a relevé un indice.
const avertissementAppareilCompromis =
    'Ce téléphone semble rooté ou jailbreaké : l’urgence est fermée et '
    'tout déblocage accordé est signalé dans le journal.';

class _DialogueDeblocage extends StatefulWidget {
  const _DialogueDeblocage({
    required this.besoins,
    required this.urgencePossible,
    required this.appareilCompromis,
    required this.personne,
    required this.etat,
  });

  final List<Besoin> besoins;
  final bool urgencePossible;
  final bool appareilCompromis;
  final String? personne;
  final EtatFinances etat;

  @override
  State<_DialogueDeblocage> createState() => _DialogueDeblocageState();
}

class _DialogueDeblocageState extends State<_DialogueDeblocage> {
  final _motif = TextEditingController();
  final _code = TextEditingController();
  late VoieDeblocage? _voie = widget.personne != null
      ? VoieDeblocage.confiance
      : widget.urgencePossible
      ? VoieDeblocage.urgence
      : null;
  String? _erreur;

  @override
  void dispose() {
    _motif.dispose();
    _code.dispose();
    super.dispose();
  }

  void _valider() {
    final motif = _motif.text.trim();
    if (motif.isEmpty) {
      setState(() => _erreur = CodeRefus.motifObligatoire.libelle);
      return;
    }
    switch (_voie) {
      case VoieDeblocage.confiance:
        final code = _code.text.trim();
        if (code.length != 6) {
          setState(() => _erreur = 'Le code compte 6 chiffres.');
          return;
        }
        Navigator.pop(context, DeblocageConfiance(motif: motif, code: code));
      case VoieDeblocage.urgence:
        Navigator.pop(context, DeblocageUrgence(motif: motif));
      case null:
        Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final aucuneVoie = _voie == null;
    return AlertDialog(
      title: const Text('Déblocage nécessaire'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final b in widget.besoins)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(decrireBesoin(b, widget.etat)),
              ),
            const Text(
              'Le déblocage et son motif restent dans le journal et les '
              'rapports.',
            ),
            if (widget.appareilCompromis) ...[
              const SizedBox(height: 12),
              Text(
                avertissementAppareilCompromis,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
            const SizedBox(height: 12),
            if (aucuneVoie)
              const Text(
                'Aucune voie possible : seule une personne de confiance peut '
                'autoriser cette opération. Désignez-la dans Plus.',
              )
            else ...[
              RadioGroup<VoieDeblocage>(
                groupValue: _voie,
                onChanged: (v) => setState(() => _voie = v),
                child: Column(
                  children: [
                    if (widget.personne != null)
                      RadioListTile<VoieDeblocage>(
                        value: VoieDeblocage.confiance,
                        contentPadding: EdgeInsets.zero,
                        title: Text('Code de ${widget.personne}'),
                      ),
                    if (widget.urgencePossible)
                      const RadioListTile<VoieDeblocage>(
                        value: VoieDeblocage.urgence,
                        contentPadding: EdgeInsets.zero,
                        title: Text('Urgence'),
                        subtitle: Text('Une seule par trimestre civil.'),
                      ),
                  ],
                ),
              ),
              if (_voie == VoieDeblocage.confiance)
                TextField(
                  controller: _code,
                  keyboardType: TextInputType.number,
                  maxLength: 6,
                  autocorrect: false,
                  enableSuggestions: false,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(
                    labelText: 'Code à usage unique',
                  ),
                ),
              TextField(
                controller: _motif,
                maxLength: 200,
                decoration: const InputDecoration(labelText: 'Motif'),
              ),
              if (_erreur != null)
                Text(
                  _erreur!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(aucuneVoie ? 'Fermer' : 'Renoncer'),
        ),
        if (!aucuneVoie)
          FilledButton(onPressed: _valider, child: const Text('Débloquer')),
      ],
    );
  }
}
