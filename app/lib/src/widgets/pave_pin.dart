import 'package:finance_domain/finance_domain.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Pavé de saisie du PIN : 6 points et un clavier numérique.
///
/// Le code n'est jamais affiché ni passé par le clavier du système
/// (pas de saisie prédictive, pas de presse-papiers). Sur ordinateur, les
/// touches physiques 0–9 et Retour arrière sont lues directement (événements
/// clavier bruts, sans champ de texte ni méthode de saisie).
class PavePin extends StatefulWidget {
  const PavePin({required this.onSaisi, this.actif = true, super.key});

  /// Appelé avec les 6 chiffres ; le pavé se vide ensuite.
  final Future<void> Function(String pin) onSaisi;
  final bool actif;

  @override
  State<PavePin> createState() => _PavePinState();
}

class _PavePinState extends State<PavePin> {
  String _saisie = '';
  bool _occupe = false;

  Future<void> _ajouter(String chiffre) async {
    if (_occupe || !widget.actif || _saisie.length >= longueurPin) return;
    setState(() => _saisie += chiffre);
    if (_saisie.length == longueurPin) {
      setState(() => _occupe = true);
      final pin = _saisie;
      try {
        await widget.onSaisi(pin);
      } finally {
        if (mounted) {
          setState(() {
            _saisie = '';
            _occupe = false;
          });
        }
      }
    }
  }

  void _retirer() {
    if (_occupe || _saisie.isEmpty) return;
    setState(() => _saisie = _saisie.substring(0, _saisie.length - 1));
  }

  static final Map<LogicalKeyboardKey, String> _chiffres = {
    for (var i = 0; i <= 9; i++) ...{
      LogicalKeyboardKey(LogicalKeyboardKey.digit0.keyId + i): '$i',
      LogicalKeyboardKey(LogicalKeyboardKey.numpad0.keyId + i): '$i',
    },
  };

  KeyEventResult _touche(FocusNode _, KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final chiffre = _chiffres[e.logicalKey];
    if (chiffre != null) {
      _ajouter(chiffre);
      return KeyEventResult.handled;
    }
    if (e.logicalKey == LogicalKeyboardKey.backspace) {
      _retirer();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) =>
      Focus(autofocus: true, onKeyEvent: _touche, child: _pave(context));

  Widget _pave(BuildContext context) {
    final couleurs = Theme.of(context).colorScheme;
    Widget touche(String c) =>
        _Touche(libelle: c, semantique: c, onTap: () => _ajouter(c));
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          label: '${_saisie.length} chiffres saisis sur $longueurPin',
          excludeSemantics: true,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < longueurPin; i++)
                Container(
                  key: ValueKey('point-$i'),
                  margin: const EdgeInsets.all(8),
                  width: 16,
                  height: 16,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: couleurs.primary, width: 2),
                    color: i < _saisie.length ? couleurs.primary : null,
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (_occupe)
          const Padding(
            padding: EdgeInsets.all(8),
            child: CircularProgressIndicator(),
          ),
        for (final ligne in const [
          ['1', '2', '3'],
          ['4', '5', '6'],
          ['7', '8', '9'],
        ])
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [for (final c in ligne) touche(c)],
          ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(width: 88, height: 72),
            touche('0'),
            _Touche(
              // Icône plutôt que « ⌫ » : sur le web, ce caractère exigerait
              // une police téléchargée chez Google (bloquée par la CSP).
              icone: Icons.backspace_outlined,
              semantique: 'Effacer un chiffre',
              onTap: _retirer,
            ),
          ],
        ),
      ],
    );
  }
}

class _Touche extends StatelessWidget {
  const _Touche({
    required this.semantique,
    required this.onTap,
    this.libelle,
    this.icone,
  });

  final String? libelle;
  final IconData? icone;
  final String semantique;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(4),
    child: SizedBox(
      width: 80,
      height: 64,
      child: Semantics(
        button: true,
        label: semantique,
        excludeSemantics: true,
        child: TextButton(
          onPressed: onTap,
          child: icone != null
              ? Icon(icone, size: 28)
              : Text(libelle!, style: const TextStyle(fontSize: 28)),
        ),
      ),
    ),
  );
}
