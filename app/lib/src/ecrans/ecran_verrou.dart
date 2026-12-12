import 'dart:async';

import 'package:finance_domain/finance_domain.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../fournisseurs.dart';
import '../session.dart';
import '../widgets/pave_pin.dart';
import 'ecran_code_oublie.dart';

/// Écran de verrouillage (US-01) : PIN ou biométrie, attente croissante.
class EcranVerrou extends ConsumerStatefulWidget {
  const EcranVerrou({super.key});

  @override
  ConsumerState<EcranVerrou> createState() => _EcranVerrouState();
}

class _EcranVerrouState extends ConsumerState<EcranVerrou> {
  String? _message;
  DateTime? _bloqueJusqua;
  bool _biometrie = false;
  Timer? _minuteur;

  @override
  void initState() {
    super.initState();
    unawaited(_preparer());
  }

  @override
  void dispose() {
    _minuteur?.cancel();
    super.dispose();
  }

  Future<void> _preparer() async {
    final acces = ref.read(serviceAccesProvider);
    final bloque = await acces.blocageEnCours();
    final bio = await acces.biometrieActive();
    if (!mounted) return;
    setState(() => _biometrie = bio);
    if (bloque != null) _bloquer(bloque.jusqua);
    if (bio) await _parBiometrie();
  }

  void _bloquer(DateTime jusqua) {
    _minuteur?.cancel();
    setState(() => _bloqueJusqua = jusqua);
    _minuteur = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (!DateTime.now().toUtc().isBefore(jusqua)) {
        _minuteur?.cancel();
        setState(() {
          _bloqueJusqua = null;
          _message = null;
        });
      } else {
        setState(() {});
      }
    });
  }

  Future<void> _saisi(String pin) async {
    final r = await ref.read(serviceAccesProvider).verifierPin(pin);
    if (!mounted) return;
    switch (r) {
      case PinAccepte():
        ref.read(sessionProvider.notifier).ouvrir();
      case PinIncorrect(:final essaisAvantAttente, :final bloqueJusqua):
        setState(
          () => _message = essaisAvantAttente > 0
              ? 'Code incorrect. Encore $essaisAvantAttente '
                    '${essaisAvantAttente > 1 ? 'essais' : 'essai'} '
                    'avant une attente.'
              : 'Code incorrect.',
        );
        if (bloqueJusqua != null) _bloquer(bloqueJusqua);
      case AccesBloque(:final jusqua):
        _bloquer(jusqua);
    }
  }

  Future<void> _parBiometrie() async {
    final ok = await ref.read(serviceAccesProvider).deverrouillerParBiometrie();
    if (!mounted) return;
    if (ok) {
      _minuteur?.cancel();
      ref.read(sessionProvider.notifier).ouvrir();
    }
  }

  static String _duree(Duration d) {
    final s = d.inSeconds < 0 ? 0 : d.inSeconds;
    if (s < 60) return '$s s';
    final m = s ~/ 60;
    final r = s % 60;
    return r == 0 ? '$m min' : '$m min $r s';
  }

  @override
  Widget build(BuildContext context) {
    final bloque = _bloqueJusqua;
    final attente = bloque?.difference(DateTime.now().toUtc());
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                const Icon(Icons.lock_outline, size: 40),
                const SizedBox(height: 8),
                Text(
                  'Saisissez votre code',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                SizedBox(
                  height: 56,
                  child: Center(
                    child: Text(
                      attente != null
                          ? 'Trop d’essais. Réessayez dans ${_duree(attente)}.'
                          : _message ?? '',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                ),
                PavePin(onSaisi: _saisi, actif: bloque == null),
                const SizedBox(height: 8),
                if (_biometrie)
                  TextButton.icon(
                    onPressed: _parBiometrie,
                    icon: const Icon(Icons.fingerprint),
                    label: const Text('Utiliser la biométrie'),
                  ),
                TextButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const EcranCodeOublie(),
                    ),
                  ),
                  child: const Text('Code oublié ?'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
