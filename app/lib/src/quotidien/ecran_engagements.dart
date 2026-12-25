import 'package:finance_domain/finance_domain.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../fournisseurs.dart';
import '../widgets/mise_en_page.dart';
import 'champs.dart';
import 'ecran_principal.dart';
import 'finances.dart';
import 'formulaires_operations.dart';
import 'libelles.dart';
import 'suivi.dart';

/// Engagements fixes : prélevés avant les coffres à chaque salaire (R1).
/// Le paiement est une dépense liée à l'engagement (Q14). US-08 : statut
/// payé / en retard et rappel la veille.
class EcranEngagements extends ConsumerWidget {
  const EcranEngagements({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final e = ref.watch(etatFinancesProvider)!;
    final jour = aujourdhui(ref);
    final planificateur = ref.watch(planificateurRappelsProvider);
    final autorises = ref.watch(rappelsAutorisesProvider).value;
    final erreur = Theme.of(context).colorScheme.error;
    return Scaffold(
      appBar: AppBar(title: const Text('Engagements fixes')),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.add),
        label: const Text('Nouvel engagement'),
        onPressed: () => ouvrir(context, const FormulaireEngagement()),
      ),
      body: ColonneLecture(
        child: ListView(
          padding: const EdgeInsets.only(bottom: 88),
          children: [
            if (!planificateur.disponible)
              const ListTile(
                leading: Icon(Icons.notifications_off_outlined),
                title: Text('Pas de rappel dans le navigateur'),
                subtitle: Text(
                  'Les échéances sont signalées sur l’accueil. Les rappels '
                  'la veille sonnent sur Android et iPhone.',
                ),
              )
            else if (autorises == false)
              ListTile(
                leading: const Icon(Icons.notifications_active_outlined),
                title: const Text('Activer les rappels'),
                subtitle: const Text(
                  'Une notification la veille de chaque échéance, à 9 h.',
                ),
                onTap: () async {
                  await planificateur.demanderAutorisation();
                  ref.invalidate(rappelsAutorisesProvider);
                  await synchroniserRappels(
                    planificateur,
                    ref.read(etatFinancesProvider),
                    ref.read(heureSystemeProvider).maintenant(),
                  );
                },
              ),
            for (final g in e.engagements.values)
              Builder(
                builder: (context) {
                  final s = statutEcheances(g, jour);
                  final aPayer =
                      s.etat == EtatEcheance.enRetard ||
                      s.etat == EtatEcheance.aPayerAujourdhui;
                  return ListTile(
                    title: Text(g.nom),
                    isThreeLine: true,
                    subtitle: Text(
                      '${['${gnf(g.montant)} le ${g.jourDuMois}', 'réservé ${gnf(g.reserve)}', if (g.arreteLe != null) 'arrêté au ${formaterJour(g.arreteLe!)}'].join(' · ')}\n${libelleStatut(s)}',
                      style: aPayer ? TextStyle(color: erreur) : null,
                    ),
                    trailing: s.etat == EtatEcheance.termine
                        ? null
                        : TextButton(
                            onPressed: () => ouvrir(
                              context,
                              FormulaireDepense(engagement: g.id),
                            ),
                            child: const Text('Payer'),
                          ),
                    onTap: g.arreteLe != null
                        ? null
                        : () => _arreter(context, ref, g),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _arreter(
    BuildContext context,
    WidgetRef ref,
    Engagement g,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text('Arrêter « ${g.nom} » ?'),
        content: const Text(
          'Effet à la prochaine période : la réserve en cours reste due.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: const Text('Garder'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, true),
            child: const Text('Arrêter'),
          ),
        ],
      ),
    );
    if (ok == true && context.mounted) {
      await envoyer(context, ref, ArreterEngagement(g.id));
    }
  }
}

class FormulaireEngagement extends ConsumerStatefulWidget {
  const FormulaireEngagement({super.key});

  @override
  ConsumerState<FormulaireEngagement> createState() =>
      _FormulaireEngagementState();
}

class _FormulaireEngagementState extends ConsumerState<FormulaireEngagement> {
  final _cle = GlobalKey<FormState>();
  final _nom = TextEditingController();
  final _montant = TextEditingController();
  final _jour = TextEditingController();
  String? _compte;

  @override
  void dispose() {
    _nom.dispose();
    _montant.dispose();
    _jour.dispose();
    super.dispose();
  }

  Future<void> _valider() async {
    if (!_cle.currentState!.validate()) return;
    final r = await envoyer(
      context,
      ref,
      CreerEngagement(
        id: nouvelId(),
        nom: _nom.text,
        montant: ChampMontant.lire(_montant)!,
        jourDuMois: int.parse(_jour.text),
        compte: _compte!,
      ),
    );
    if (r != null && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final e = ref.watch(etatFinancesProvider)!;
    return PageFormulaire(
      titre: 'Nouvel engagement',
      cle: _cle,
      action: 'Créer',
      onValider: _valider,
      enfants: [
        TextFormField(
          controller: _nom,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Nom (ex. Maison)'),
          validator: (t) =>
              (t ?? '').trim().isEmpty ? CodeRefus.nomVide.libelle : null,
        ),
        ChampMontant(controleur: _montant, libelle: 'Montant mensuel'),
        TextFormField(
          controller: _jour,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: const InputDecoration(labelText: 'Jour du mois (1 à 31)'),
          validator: (t) {
            final v = int.tryParse(t ?? '');
            return v == null || v < 1 || v > 31 ? 'Entre 1 et 31.' : null;
          },
        ),
        ChampChoix(
          libelle: 'Compte de paiement',
          options: {
            for (final c in e.comptes.values)
              if (!c.archive) c.id: c.nom,
          },
          valeur: _compte,
          onChanged: (v) => setState(() => _compte = v),
        ),
      ],
    );
  }
}
