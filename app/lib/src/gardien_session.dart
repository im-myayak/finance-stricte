import 'package:finance_domain/finance_domain.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'application.dart';
import 'session.dart';

final minuterieProvider = Provider<MinuterieVerrouillage>(
  (ref) => MinuterieVerrouillage(),
);

/// Verrouillage automatique et écran masqué (US-01, CDC « Sécurité »).
///
/// - Dès que l'app perd le premier plan, un voile neutre couvre le contenu
///   (complète FLAG_SECURE sur Android et le voile natif sur iOS).
/// - Après 60 s hors du premier plan, la session se verrouille.
/// - Verrouillée, l'app reste en mémoire sous l'écran de code, sans être
///   peinte ni lue par l'accessibilité.
class GardienSession extends ConsumerStatefulWidget {
  const GardienSession({required this.child, super.key});
  final Widget child;

  @override
  ConsumerState<GardienSession> createState() => _GardienSessionState();
}

class _GardienSessionState extends ConsumerState<GardienSession>
    with WidgetsBindingObserver {
  bool _masque = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState etat) {
    final minuterie = ref.read(minuterieProvider);
    switch (etat) {
      case AppLifecycleState.resumed:
        if (minuterie.premierPlan()) {
          ref.read(sessionProvider.notifier).verrouiller();
        }
        setState(() => _masque = false);
      case AppLifecycleState.inactive:
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
        minuterie.arrierePlan();
        setState(() => _masque = true);
      case AppLifecycleState.detached:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final verrouillee = ref.watch(sessionProvider) == EtatSession.verrouillee;
    return Stack(
      fit: StackFit.expand,
      children: [
        Visibility(
          visible: !verrouillee,
          maintainState: true,
          child: widget.child,
        ),
        if (verrouillee) const VoileVerrou(),
        if (_masque) const _VoileConfidentialite(),
      ],
    );
  }
}

class _VoileConfidentialite extends StatelessWidget {
  const _VoileConfidentialite();

  @override
  Widget build(BuildContext context) => ColoredBox(
    key: const ValueKey('voile-confidentialite'),
    color: Theme.of(context).colorScheme.surface,
    child: const Center(
      child: Icon(Icons.lock_outline, size: 64, semanticLabel: 'Masqué'),
    ),
  );
}
