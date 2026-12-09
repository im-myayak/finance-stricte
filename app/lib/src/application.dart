import 'package:finance_data/finance_data.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'fournisseurs.dart';

class ApplicationFinance extends StatelessWidget {
  const ApplicationFinance({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Finance stricte',
      debugShowCheckedModeBanner: false,
      locale: const Locale('fr'),
      theme: ThemeData(colorSchemeSeed: const Color(0xFF1B5E20)),
      home: const EcranDemarrage(),
    );
  }
}

/// Écran provisoire du lot 0 : confirme que la base chiffrée s'ouvre.
class EcranDemarrage extends ConsumerWidget {
  const EcranDemarrage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final base = ref.watch(baseFinanceProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Finance stricte')),
      body: Center(
        child: switch (base) {
          AsyncData() => const Text('Base chiffrée prête.'),
          // Message générique : aucun détail technique ni donnée affichés.
          AsyncError(:final error) => Text(
            error is ChiffrementIndisponible
                ? 'Chiffrement indisponible : ouverture refusée.'
                : 'Impossible d’ouvrir la base.',
          ),
          _ => const CircularProgressIndicator(),
        },
      ),
    );
  }
}
