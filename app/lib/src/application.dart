import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'ecrans/ecran_accueil.dart';
import 'ecrans/ecran_bienvenue.dart';
import 'ecrans/ecran_verrou.dart';
import 'session.dart';
import 'gardien_session.dart';

class ApplicationFinance extends StatelessWidget {
  const ApplicationFinance({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Finance stricte',
      debugShowCheckedModeBanner: false,
      locale: const Locale('fr'),
      theme: ThemeData(colorSchemeSeed: const Color(0xFF1B5E20)),
      home: const _Racine(),
      builder: (context, enfant) => GardienSession(child: enfant!),
    );
  }
}

class _Racine extends ConsumerWidget {
  const _Racine();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final etat = ref.watch(sessionProvider);
    return switch (etat) {
      EtatSession.demarrage => const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      ),
      EtatSession.premierLancement => const EcranBienvenue(),
      EtatSession.verrouillee || EtatSession.ouverte => const EcranAccueil(),
    };
  }
}

/// Écran de verrouillage posé par-dessus l'app : après déverrouillage,
/// l'utilisateur retrouve l'écran où il était.
class VoileVerrou extends StatelessWidget {
  const VoileVerrou({super.key});

  @override
  Widget build(BuildContext context) => HeroControllerScope.none(
    child: Navigator(
      onGenerateRoute: (_) =>
          MaterialPageRoute<void>(builder: (_) => const EcranVerrou()),
    ),
  );
}
