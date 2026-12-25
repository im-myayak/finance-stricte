import 'dart:convert';
import 'dart:typed_data';

import 'package:finance_domain/finance_domain.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../fournisseurs.dart';
import '../widgets/dates.dart';
import '../widgets/mise_en_page.dart';

/// Q22 : journal local des plantages, exportable à la main. Rien n'est
/// envoyé : l'utilisateur choisit où enregistrer le fichier texte.
class EcranPlantages extends ConsumerStatefulWidget {
  const EcranPlantages({super.key});

  @override
  ConsumerState<EcranPlantages> createState() => _EcranPlantagesState();
}

class _EcranPlantagesState extends ConsumerState<EcranPlantages> {
  late Future<List<RapportPlantage>> _rapports = _lire();
  String? _message;

  Future<List<RapportPlantage>> _lire() =>
      ref.read(journalPlantagesProvider).lire();

  Future<void> _exporter() async {
    final texte = await ref.read(journalPlantagesProvider).exporter();
    final ok = await ref
        .read(selecteurFichiersProvider)
        .enregistrer(
          'plantages-finance-stricte-${dateIso(DateTime.now())}.txt',
          Uint8List.fromList(utf8.encode(texte)),
          titre: 'Enregistrer le journal des plantages',
        );
    if (!mounted) return;
    setState(() => _message = ok ? 'Journal enregistré.' : null);
  }

  Future<void> _effacer() async {
    await ref.read(journalPlantagesProvider).effacer();
    setState(() {
      _rapports = _lire();
      _message = 'Journal vidé.';
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Journal des plantages')),
    body: ColonneLecture(
      child: FutureBuilder<List<RapportPlantage>>(
        future: _rapports,
        builder: (context, instantane) {
          final rapports = instantane.data ?? const <RapportPlantage>[];
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const Text(
                'Les plantages restent sur ce téléphone. Ils ne contiennent '
                'aucun montant ni texte saisi : chiffres et citations sont '
                'masqués. Rien n’est envoyé ; vous pouvez exporter le '
                'fichier pour le transmettre vous-même.',
              ),
              const SizedBox(height: 12),
              Text(switch (rapports.length) {
                0 => 'Aucun plantage enregistré.',
                1 => '1 plantage enregistré.',
                final n => '$n plantages enregistrés.',
              }),
              const SizedBox(height: 12),
              for (final r in rapports.reversed)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(r.type),
                  subtitle: Text(
                    '${dateIso(r.instant.toLocal())} · ${r.message}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: rapports.isEmpty ? null : _exporter,
                child: const Text('Exporter'),
              ),
              TextButton(
                onPressed: rapports.isEmpty ? null : _effacer,
                child: const Text('Vider le journal'),
              ),
              if (_message != null) Text(_message!),
            ],
          );
        },
      ),
    ),
  );
}
