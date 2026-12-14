import 'package:finance_domain/finance_domain.dart';
import 'package:material_ui/material_ui.dart';

/// Pavé de saisie du PIN : 6 points et un clavier numérique.
///
/// Le code n'est jamais affiché ni passé par le clavier du système
/// (pas de saisie prédictive, pas de presse-papiers).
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

  @override
  Widget build(BuildContext context) {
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
              libelle: '⌫',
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
    required this.libelle,
    required this.semantique,
    required this.onTap,
  });

  final String libelle;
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
          child: Text(libelle, style: const TextStyle(fontSize: 28)),
        ),
      ),
    ),
  );
}
