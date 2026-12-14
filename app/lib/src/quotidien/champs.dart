import 'package:finance_domain/finance_domain.dart';
import 'package:material_ui/material_ui.dart';

import 'libelles.dart';

/// Montant en GNF, entier positif (« 5 000 000 »).
class ChampMontant extends StatelessWidget {
  const ChampMontant({
    required this.controleur,
    required this.libelle,
    this.facultatif = false,
    this.autofocus = false,
    super.key,
  });

  final TextEditingController controleur;
  final String libelle;

  /// Vide accepté (vaut 0), par exemple pour des frais.
  final bool facultatif;
  final bool autofocus;

  /// Valeur saisie, 0 si vide et facultatif.
  static Gnf? lire(TextEditingController c) =>
      c.text.trim().isEmpty ? Gnf.zero : analyserMontantGnf(c.text);

  @override
  Widget build(BuildContext context) => TextFormField(
    controller: controleur,
    autofocus: autofocus,
    keyboardType: TextInputType.number,
    autocorrect: false,
    enableSuggestions: false,
    decoration: InputDecoration(labelText: libelle, suffixText: 'GNF'),
    validator: (t) {
      if ((t ?? '').trim().isEmpty) {
        return facultatif ? null : 'Montant obligatoire.';
      }
      final m = analyserMontantGnf(t!);
      if (m == null || m.estNegatif || (!facultatif && m.estNul)) {
        return 'Montant invalide (GNF, sans décimales).';
      }
      return null;
    },
  );
}

/// Choix d'une date entre [premier] et [dernier] inclus.
class ChampJour extends StatelessWidget {
  const ChampJour({
    required this.valeur,
    required this.premier,
    required this.dernier,
    required this.onChanged,
    this.libelle = 'Date',
    super.key,
  });

  final Jour valeur;
  final Jour premier;
  final Jour dernier;
  final ValueChanged<Jour> onChanged;
  final String libelle;

  static DateTime _dt(Jour j) => DateTime(j.annee, j.mois, j.jour);

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: const Icon(Icons.event_outlined),
    title: Text(libelle),
    subtitle: Text(formaterJour(valeur)),
    onTap: () async {
      final d = await showDatePicker(
        context: context,
        initialDate: _dt(valeur),
        firstDate: _dt(premier),
        lastDate: _dt(dernier),
      );
      if (d != null) onChanged(Jour(d.year, d.month, d.day));
    },
  );
}

/// Liste déroulante simple, valeurs identifiées par chaîne.
class ChampChoix extends StatelessWidget {
  const ChampChoix({
    required this.libelle,
    required this.options,
    required this.valeur,
    required this.onChanged,
    super.key,
  });

  final String libelle;
  final Map<String, String> options;
  final String? valeur;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) => DropdownButtonFormField<String>(
    key: ValueKey('$libelle|$valeur|${options.length}'),
    initialValue: options.containsKey(valeur) ? valeur : null,
    isExpanded: true,
    decoration: InputDecoration(labelText: libelle),
    items: [
      for (final MapEntry(:key, :value) in options.entries)
        DropdownMenuItem(value: key, child: Text(value)),
    ],
    onChanged: onChanged,
    validator: (v) => v == null ? 'Choix obligatoire.' : null,
  );
}

/// Formulaire en page : titre, champs, bouton principal.
class PageFormulaire extends StatelessWidget {
  const PageFormulaire({
    required this.titre,
    required this.cle,
    required this.enfants,
    required this.action,
    required this.onValider,
    this.occupe = false,
    super.key,
  });

  final String titre;
  final GlobalKey<FormState> cle;
  final List<Widget> enfants;
  final String action;
  final VoidCallback onValider;
  final bool occupe;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(titre)),
    body: Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Form(
          key: cle,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              ...enfants,
              const SizedBox(height: 16),
              FilledButton(
                onPressed: occupe ? null : onValider,
                child: Text(action),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
