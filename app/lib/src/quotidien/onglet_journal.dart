import 'package:finance_domain/finance_domain.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../fournisseurs.dart';
import '../widgets/dates.dart';
import '../widgets/mise_en_page.dart';
import 'finances.dart';
import 'libelles.dart';

/// Entrées du journal, de la plus récente à la plus ancienne.
final entreesJournalProvider = FutureProvider<List<EntreeJournal>>((ref) async {
  ref.watch(revisionProvider);
  final moteur = await ref.watch(moteurProvider.future);
  final entrees = await moteur.journal().toList();
  return entrees.reversed.toList();
});

/// Journal (R5) : tout est visible, rien ne se modifie ; une erreur se
/// corrige par une annulation, elle-même inscrite.
class OngletJournal extends ConsumerWidget {
  const OngletJournal({required this.etat, super.key});

  final EtatFinances etat;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entrees = ref.watch(entreesJournalProvider);
    final couleurs = Theme.of(context).colorScheme;
    return ColonneLecture(
      child: switch (entrees) {
        AsyncData(:final value) => ListView.separated(
          padding: const EdgeInsets.all(12),
          itemCount: value.length + 1,
          separatorBuilder: (_, _) => const Divider(height: 1),
          itemBuilder: (context, i) {
            if (i == 0) {
              return const ListTile(
                leading: Icon(Icons.verified_outlined),
                title: Text('Journal chaîné, vérifié à l’ouverture'),
                subtitle: Text(
                  'Touchez une opération pour l’annuler. Rien n’est jamais '
                  'modifié ni supprimé.',
                ),
              );
            }
            final e = value[i - 1];
            final annulee = etat.annulees.contains(e.sequence);
            final depassement = e.donnees['depassement'] == true;
            final annulable =
                !annulee && etat.operations.containsKey(e.sequence);
            return ListTile(
              title: Text(
                decrireEntree(e, etat),
                style: annulee
                    ? const TextStyle(decoration: TextDecoration.lineThrough)
                    : null,
              ),
              subtitle: Text(
                [
                  'N° ${e.sequence}',
                  formaterDateHeure(e.horodatage),
                  if (annulee) 'annulée',
                  if (depassement) 'DÉPASSEMENT',
                ].join(' · '),
                style: depassement ? TextStyle(color: couleurs.error) : null,
              ),
              onTap: annulable ? () => _annuler(context, ref, e) : null,
            );
          },
        ),
        AsyncError() => const Center(child: Text('Journal illisible.')),
        _ => const Center(child: CircularProgressIndicator()),
      },
    );
  }

  /// Q8 : dépense ou transfert libres pendant 24 h ; le reste passe par R4.
  Future<void> _annuler(
    BuildContext context,
    WidgetRef ref,
    EntreeJournal e,
  ) async {
    final motif = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Annuler cette opération ?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(decrireEntree(e, etat)),
            const SizedBox(height: 8),
            const Text(
              'Une dépense ou un transfert s’annule librement pendant 24 h. '
              'Au-delà, ou pour un revenu ou un versement de coffre, un '
              'déblocage est demandé.',
            ),
            TextField(
              controller: motif,
              autofocus: true,
              decoration: const InputDecoration(labelText: 'Motif'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: const Text('Garder'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, true),
            child: const Text('Annuler l’opération'),
          ),
        ],
      ),
    );
    final texte = motif.text;
    if (ok != true || !context.mounted) return;
    final r = await envoyer(context, ref, Annuler(e.sequence, texte));
    if (r != null && context.mounted) signaler(context, 'Opération annulée.');
  }
}
