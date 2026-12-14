import 'package:material_ui/material_ui.dart';

import 'ecran_creation_pin.dart';
import 'ecran_restauration.dart';
import '../widgets/mise_en_page.dart';

/// Premier lancement : créer son code ou restaurer une sauvegarde.
class EcranBienvenue extends StatelessWidget {
  const EcranBienvenue({super.key});

  @override
  Widget build(BuildContext context) {
    final texte = Theme.of(context).textTheme;
    return Scaffold(
      body: ColonneLecture(
        largeurMax: LargeurContenu.formulaire,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Spacer(),
                Text('Finance stricte', style: texte.headlineMedium),
                const SizedBox(height: 16),
                const Text(
                  'L’épargne d’abord, des plafonds qui bloquent, des coffres '
                  'verrouillés. Vos données restent sur cet appareil, '
                  'chiffrées.',
                ),
                const Spacer(),
                FilledButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const EcranCreationPin(),
                    ),
                  ),
                  child: const Text('Créer mon code'),
                ),
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          const EcranRestauration(premierLancement: true),
                    ),
                  ),
                  child: const Text('Restaurer une sauvegarde'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
