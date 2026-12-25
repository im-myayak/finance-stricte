import 'package:finance_domain/finance_domain.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../ecrans/ecran_plantages.dart';
import '../ecrans/ecran_sauvegarde.dart';
import '../fournisseurs.dart';
import '../plateforme/cablage.dart' as plateforme;
import '../widgets/mise_en_page.dart';
import 'ecran_comptes.dart';
import 'ecran_confiance.dart';
import 'ecran_engagements.dart';
import 'ecran_rapports.dart';
import 'ecran_principal.dart';
import 'finances.dart';
import 'libelles.dart';

/// Comptes, engagements, personne de confiance et réglages.
class OngletPlus extends ConsumerWidget {
  const OngletPlus({required this.etat, super.key});

  final EtatFinances etat;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = etat.periodeOuverte!;
    final jour = aujourdhui(ref);
    final active = etat.personneActive(jour);
    final attente = etat.remplacementEnAttente(jour);
    return ColonneLecture(
      child: ListView(
        children: [
          if (plateforme.surLeWeb) const AvertissementWeb(),
          ListTile(
            leading: const Icon(Icons.account_balance_wallet_outlined),
            title: const Text('Comptes'),
            subtitle: const Text('Espèces, banque, Mobile Money'),
            onTap: () => ouvrir(context, const EcranComptes()),
          ),
          ListTile(
            leading: const Icon(Icons.event_repeat_outlined),
            title: const Text('Engagements fixes'),
            subtitle: const Text('Prélevés en premier sur le salaire (R1)'),
            onTap: () => ouvrir(context, const EcranEngagements()),
          ),
          ListTile(
            leading: const Icon(Icons.bar_chart),
            title: const Text('Rapports'),
            subtitle: const Text('Bilan du mois et 12 derniers mois'),
            onTap: () => ouvrir(context, const EcranRapports()),
          ),
          ListTile(
            leading: const Icon(Icons.verified_user_outlined),
            title: const Text('Personne de confiance'),
            subtitle: Text(
              active == null
                  ? 'Aucune : désignez-la pour pouvoir débloquer.'
                  : attente == null
                  ? active.nom
                  : '${active.nom}, remplacée par ${attente.nom} le '
                        '${formaterJour(attente.effet)}',
            ),
            onTap: () => ouvrir(context, const EcranConfiance()),
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.calendar_month_outlined),
            title: const Text('Jour de paie'),
            subtitle: Text(
              etat.jourDePaieAVenir == null
                  ? 'Le ${p.jourDePaie} (${formaterPeriode(p).toLowerCase()})'
                  : 'Le ${p.jourDePaie}, puis le ${etat.jourDePaieAVenir} '
                        'après le ${formaterJour(p.fin.ajouterJours(-1))}',
            ),
            onTap: () => _entier(
              context,
              ref,
              titre: 'Nouveau jour de paie',
              aide: 'Effet à la fin de la période en cours.',
              min: 1,
              max: 31,
              commande: ModifierJourDePaie.new,
            ),
          ),
          ListTile(
            leading: const Icon(Icons.percent),
            title: const Text('Épargne minimale des autres revenus'),
            subtitle: Text('${etat.minimumEpargneActuel} %'),
            onTap: () => _entier(
              context,
              ref,
              titre: 'Épargne minimale',
              aide:
                  'Hausse immédiate, baisse à la période suivante. '
                  'Jamais sous 1 %.',
              min: 1,
              max: 100,
              commande: ModifierMinimumEpargne.new,
            ),
          ),
          const ReglageBiometrie(),
          ListTile(
            leading: const Icon(Icons.save_outlined),
            title: const Text('Sauvegarde'),
            onTap: () => ouvrir(context, const EcranSauvegarde()),
          ),
          ListTile(
            leading: const Icon(Icons.bug_report_outlined),
            title: const Text('Journal des plantages'),
            subtitle: const Text('Local, sans montants, exportable'),
            onTap: () => ouvrir(context, const EcranPlantages()),
          ),
        ],
      ),
    );
  }

  Future<void> _entier(
    BuildContext context,
    WidgetRef ref, {
    required String titre,
    required String aide,
    required int min,
    required int max,
    required Commande Function(int) commande,
  }) async {
    final c = TextEditingController();
    final v = await showDialog<int>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(titre),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(aide),
            TextField(
              controller: c,
              autofocus: true,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(labelText: 'De $min à $max'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () {
              final n = int.tryParse(c.text);
              if (n != null && n >= min && n <= max) Navigator.pop(d, n);
            },
            child: const Text('Valider'),
          ),
        ],
      ),
    );
    if (v == null || !context.mounted) return;
    await envoyer(context, ref, commande(v));
  }
}

class ReglageBiometrie extends ConsumerStatefulWidget {
  const ReglageBiometrie({super.key});

  @override
  ConsumerState<ReglageBiometrie> createState() => _ReglageBiometrieState();
}

class _ReglageBiometrieState extends ConsumerState<ReglageBiometrie> {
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
class AvertissementWeb extends StatelessWidget {
  const AvertissementWeb({super.key});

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
