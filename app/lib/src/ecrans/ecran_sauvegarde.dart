import 'package:finance_data/finance_data.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../fournisseurs.dart';
import '../widgets/dates.dart';
import 'ecran_restauration.dart';
import '../widgets/mise_en_page.dart';

/// Sauvegarde chiffrée (US-10) : export protégé par mot de passe.
class EcranSauvegarde extends ConsumerStatefulWidget {
  const EcranSauvegarde({super.key});

  @override
  ConsumerState<EcranSauvegarde> createState() => _EcranSauvegardeState();
}

class _EcranSauvegardeState extends ConsumerState<EcranSauvegarde> {
  final _mdp = TextEditingController();
  final _confirmation = TextEditingController();
  String? _message;
  bool _erreur = false;
  bool _occupe = false;

  @override
  void dispose() {
    _mdp.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  void _dire(String m, {bool erreur = false}) => setState(() {
    _message = m;
    _erreur = erreur;
  });

  Future<void> _exporter() async {
    if (_mdp.text != _confirmation.text) {
      return _dire('Les deux mots de passe diffèrent.', erreur: true);
    }
    try {
      validerMotDePasseSauvegarde(_mdp.text);
    } on MotDePasseTropFaible {
      return _dire(
        'Au moins $longueurMinimaleMotDePasse caractères.',
        erreur: true,
      );
    }
    setState(() {
      _occupe = true;
      _message = null;
    });
    try {
      final base = await ref.read(baseFinanceProvider.future);
      final coffre = ref.read(coffreClesProvider);
      final maintenant = await ref.read(horlogeProvider).instantMinimal();
      final octets = await ref
          .read(serviceSauvegardeProvider)
          .exporter(
            journal: StockageJournalDrift(base),
            cleJournal: await GestionnaireCleJournal(coffre).obtenirOuCreer(),
            motDePasse: _mdp.text,
            maintenant: maintenant,
          );
      final ok = await ref
          .read(selecteurFichiersProvider)
          .enregistrer('finance-stricte-${dateIso(maintenant)}.fsb', octets);
      _mdp.clear();
      _confirmation.clear();
      if (!mounted) return;
      _dire(
        ok
            ? 'Sauvegarde enregistrée le ${formaterDateHeure(maintenant)}. '
                  'Gardez-la hors de cet appareil et retenez le mot de passe : '
                  'sans lui, elle est illisible.'
            : 'Enregistrement annulé.',
      );
    } on Exception {
      if (mounted) _dire('Sauvegarde impossible.', erreur: true);
    } finally {
      if (mounted) setState(() => _occupe = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Sauvegarde')),
      body: ColonneLecture(
        largeurMax: LargeurContenu.formulaire,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text(
              'La sauvegarde contient tout votre journal, chiffré par un mot '
              'de passe que vous choisissez. Personne ne peut le retrouver '
              'pour vous.',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _mdp,
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              decoration: const InputDecoration(
                labelText: 'Mot de passe',
                helperText: 'Au moins $longueurMinimaleMotDePasse caractères',
              ),
            ),
            TextField(
              controller: _confirmation,
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              decoration: const InputDecoration(labelText: 'Confirmation'),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _occupe ? null : _exporter,
              child: const Text('Créer la sauvegarde'),
            ),
            if (_occupe) const LinearProgressIndicator(),
            if (_message != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  _message!,
                  style: _erreur
                      ? TextStyle(color: Theme.of(context).colorScheme.error)
                      : null,
                ),
              ),
            const Divider(height: 48),
            OutlinedButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const EcranRestauration(),
                ),
              ),
              child: const Text('Restaurer une sauvegarde'),
            ),
          ],
        ),
      ),
    );
  }
}
