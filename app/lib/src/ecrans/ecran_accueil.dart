import 'package:finance_data/finance_data.dart';
import 'package:finance_domain/finance_domain.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../fournisseurs.dart';
import '../plateforme/cablage.dart' as plateforme;
import '../widgets/mise_en_page.dart';
import '../session.dart';
import 'ecran_sauvegarde.dart';

/// Accueil provisoire : les écrans du quotidien arrivent au lot 4.
class EcranAccueil extends ConsumerWidget {
  const EcranAccueil({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final moteur = ref.watch(moteurProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Finance stricte'),
        actions: [
          IconButton(
            tooltip: 'Verrouiller',
            icon: const Icon(Icons.lock_outline),
            onPressed: () => ref.read(sessionProvider.notifier).verrouiller(),
          ),
        ],
      ),
      body: switch (moteur) {
        AsyncData() => ColonneLecture(
          child: ListView(
            children: [
              if (plateforme.surLeWeb) const _AvertissementWeb(),
              const ListTile(title: Text('Base chiffrée prête.')),
              ListTile(
                leading: const Icon(Icons.save_outlined),
                title: const Text('Sauvegarde'),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const EcranSauvegarde(),
                  ),
                ),
              ),
              const _ReglageBiometrie(),
            ],
          ),
        ),
        // Message générique : aucun détail technique ni donnée affichés.
        AsyncError(:final error) => Center(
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
        _ => const Center(child: CircularProgressIndicator()),
      },
    );
  }
}

class _ReglageBiometrie extends ConsumerStatefulWidget {
  const _ReglageBiometrie();

  @override
  ConsumerState<_ReglageBiometrie> createState() => _ReglageBiometrieState();
}

class _ReglageBiometrieState extends ConsumerState<_ReglageBiometrie> {
  bool? _active;
  bool _disponible = false;

  @override
  void initState() {
    super.initState();
    _lire();
  }

  Future<void> _lire() async {
    final acces = ref.read(serviceAccesProvider);
    final dispo = await acces.biometrieDisponible();
    final active = await acces.biometrieActive();
    if (mounted) {
      setState(() {
        _disponible = dispo;
        _active = active;
      });
    }
  }

  Future<void> _basculer(bool activer) async {
    final acces = ref.read(serviceAccesProvider);
    try {
      activer
          ? await acces.activerBiometrie()
          : await acces.desactiverBiometrie();
    } on Exception {
      // Annulé par l'utilisateur : on relit l'état réel.
    }
    await _lire();
  }

  @override
  Widget build(BuildContext context) {
    final active = _active;
    if (active == null || (!_disponible && !active)) {
      return const SizedBox.shrink();
    }
    return SwitchListTile(
      secondary: const Icon(Icons.fingerprint),
      title: const Text('Déverrouiller avec la biométrie'),
      value: active,
      onChanged: _basculer,
    );
  }
}

/// Version web (ADR 0012) : ce que le navigateur ne protège pas.
class _AvertissementWeb extends StatelessWidget {
  const _AvertissementWeb();

  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.all(12),
    child: ListTile(
      leading: const Icon(Icons.info_outline),
      title: const Text('Version web'),
      subtitle: const Text(
        'Données chiffrées dans ce navigateur seulement. Pas de biométrie ni '
        'de déblocage d’urgence : seule la personne de confiance débloque. '
        'Effacer les données du site efface tout : faites des sauvegardes.',
      ),
    ),
  );
}
