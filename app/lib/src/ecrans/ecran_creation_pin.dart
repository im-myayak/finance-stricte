import 'package:finance_domain/finance_domain.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../fournisseurs.dart';
import '../session.dart';
import '../widgets/pave_pin.dart';

/// Création du PIN (US-01) : saisie, confirmation, puis biométrie en option.
///
/// Avec [preuve] (Q16), remplace le PIN oublié au lieu d'en créer un.
class EcranCreationPin extends ConsumerStatefulWidget {
  const EcranCreationPin({this.preuve, super.key});

  final EntreeJournal? preuve;

  @override
  ConsumerState<EcranCreationPin> createState() => _EcranCreationPinState();
}

class _EcranCreationPinState extends ConsumerState<EcranCreationPin> {
  String? _premier;
  String? _message;

  Future<void> _saisi(String pin) async {
    final premier = _premier;
    if (premier == null) {
      try {
        validerNouveauPin(pin);
      } on PinRefuse catch (e) {
        setState(() => _message = e.raison.libelle);
        return;
      }
      setState(() {
        _premier = pin;
        _message = null;
      });
      return;
    }
    if (pin != premier) {
      setState(() {
        _premier = null;
        _message = 'Les deux codes diffèrent. Recommencez.';
      });
      return;
    }
    final acces = ref.read(serviceAccesProvider);
    final preuve = widget.preuve;
    if (preuve == null) {
      await acces.definirPremierPin(pin);
    } else {
      await acces.reinitialiserPin(pin, preuve);
    }
    if (preuve == null && mounted && await acces.biometrieDisponible()) {
      if (!mounted) return;
      await _proposerBiometrie(acces);
    }
    if (!mounted) return;
    Navigator.of(context).popUntil((r) => r.isFirst);
    ref.read(sessionProvider.notifier).ouvrir();
  }

  Future<void> _proposerBiometrie(ServiceAcces acces) async {
    final oui = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Biométrie'),
        content: const Text(
          'Déverrouiller aussi avec votre empreinte ou votre visage ? '
          'Le code reste toujours possible.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Plus tard'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Activer'),
          ),
        ],
      ),
    );
    if (oui ?? false) {
      try {
        await acces.activerBiometrie();
      } on Exception {
        // Refusée ou annulée : le code suffit, réglable plus tard.
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final confirmation = _premier != null;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.preuve == null ? 'Créer mon code' : 'Nouveau code'),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Text(
                  confirmation
                      ? 'Saisissez-le une seconde fois.'
                      : 'Choisissez un code à 6 chiffres.',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                SizedBox(
                  height: 48,
                  child: _message == null
                      ? null
                      : Text(
                          _message!,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                          textAlign: TextAlign.center,
                        ),
                ),
                PavePin(key: ValueKey(confirmation), onSaisi: _saisi),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
