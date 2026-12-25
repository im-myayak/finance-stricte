import 'package:finance_data/finance_data.dart';
import 'package:finance_domain/finance_domain.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../fournisseurs.dart';
import '../quotidien/ecran_principal.dart';

/// Ouverture de la base et du moteur, puis écrans du quotidien (lot 4).
class EcranAccueil extends ConsumerWidget {
  const EcranAccueil({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final moteur = ref.watch(moteurProvider);
    return switch (moteur) {
      AsyncData() => const EcranPrincipal(),
      // Message générique : aucun détail technique ni donnée affichés.
      AsyncError(:final error) => Scaffold(
        appBar: AppBar(title: const Text('Finance stricte')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(switch (error) {
              ChiffrementIndisponible() =>
                'Chiffrement indisponible : ouverture refusée.',
              JournalCorrompu() =>
                'Journal altéré : ouverture refusée. Restaurez une '
                    'sauvegarde.',
              _ => 'Impossible d’ouvrir la base.',
            }, textAlign: TextAlign.center),
          ),
        ),
      ),
      _ => const Scaffold(body: Center(child: CircularProgressIndicator())),
    };
  }
}
