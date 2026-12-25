import 'package:finance_domain/finance_domain.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/dates.dart';
import '../widgets/mise_en_page.dart';
import 'finances.dart';
import 'libelles.dart';
import 'suivi.dart';

/// US-09 : bilan du mois (période de paie, Q5) et graphiques sur 12 mois.
/// Tous les montants viennent du domaine ([Bilans]) : l'écran n'en calcule
/// aucun.
class EcranRapports extends ConsumerStatefulWidget {
  const EcranRapports({super.key});

  @override
  ConsumerState<EcranRapports> createState() => _EcranRapportsState();
}

class _EcranRapportsState extends ConsumerState<EcranRapports> {
  String? _cle;

  @override
  Widget build(BuildContext context) {
    final bilans = ref.watch(bilansProvider);
    final etat = ref.watch(etatFinancesProvider)!;
    return Scaffold(
      appBar: AppBar(title: const Text('Rapports')),
      body: switch (bilans) {
        AsyncData(:final value) when value.periodes.isNotEmpty => _contenu(
          context,
          value,
          etat,
        ),
        AsyncData() => const Center(child: Text('Aucune période.')),
        AsyncError() => const Center(child: Text('Rapport indisponible.')),
        _ => const Center(child: CircularProgressIndicator()),
      },
    );
  }

  Widget _contenu(BuildContext context, Bilans bilans, EtatFinances etat) {
    final p = bilans.periode(_cle ?? '') ?? bilans.periodes.last;
    final texte = Theme.of(context).textTheme;
    return ColonneLecture(
      child: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          DropdownButtonFormField<String>(
            initialValue: p.cle,
            decoration: const InputDecoration(labelText: 'Période de paie'),
            items: [
              for (final x in bilans.periodes.reversed)
                DropdownMenuItem(value: x.cle, child: Text(libellePeriode(x))),
            ],
            onChanged: (v) => setState(() => _cle = v),
          ),
          const SizedBox(height: 12),
          _CarteBilan(bilan: p),
          const SizedBox(height: 12),
          Text('Dépenses par catégorie', style: texte.titleMedium),
          _DepensesParCategorie(bilan: p, etat: etat),
          const SizedBox(height: 12),
          Text('Dépassements et déblocages', style: texte.titleMedium),
          if (p.deblocages.isEmpty)
            const ListTile(
              dense: true,
              title: Text('Aucun déblocage pendant cette période.'),
            ),
          for (final d in p.deblocages)
            ListTile(
              leading: Icon(
                Icons.lock_open,
                color: Theme.of(context).colorScheme.error,
              ),
              title: Text(
                '${formaterJour(d.jour)} · '
                '${d.voie == VoieDeblocage.urgence ? 'urgence' : 'personne de confiance'}'
                ' : ${d.motif}',
              ),
              subtitle: Text(
                d.besoins.map((b) => decrireBesoin(b, etat)).join('\n'),
              ),
            ),
          const SizedBox(height: 16),
          Text('12 derniers mois', style: texte.titleMedium),
          const SizedBox(height: 8),
          GraphiqueMensuel(periodes: bilans.derniers(12)),
        ],
      ),
    );
  }
}

/// « Du 25 nov. 2026 au 24 déc. 2026 », ou « Depuis le … (en cours) ».
String libellePeriode(BilanPeriode p) => p.fin == null
    ? 'Depuis le ${formaterJour(p.debut)} (en cours)'
    : 'Du ${formaterJour(p.debut)} au '
          '${formaterJour(p.fin!.ajouterJours(-1))}';

class _CarteBilan extends StatelessWidget {
  const _CarteBilan({required this.bilan});

  final BilanPeriode bilan;

  @override
  Widget build(BuildContext context) {
    final lignes = <(String, Gnf)>[
      ('Revenus', bilan.revenus),
      ('Dépenses courantes', bilan.depensesCourantes),
      ('Engagements payés', bilan.paiementsEngagements),
      if (!bilan.depensesSurCoffres.estNul)
        ('Dépenses sur coffres', bilan.depensesSurCoffres),
      ('Total des dépenses', bilan.totalDepenses),
      ('Épargne versée aux coffres', bilan.epargne),
      if (!bilan.deblocagesCoffres.estNul)
        ('Sorties de coffres (déblocages)', bilan.deblocagesCoffres),
    ];
    return Card(
      child: Column(
        children: [
          for (final (libelle, montant) in lignes)
            ListTile(
              dense: true,
              title: Text(libelle),
              trailing: Text(
                gnf(montant),
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
        ],
      ),
    );
  }
}

class _DepensesParCategorie extends StatelessWidget {
  const _DepensesParCategorie({required this.bilan, required this.etat});

  final BilanPeriode bilan;
  final EtatFinances etat;

  @override
  Widget build(BuildContext context) {
    final lignes = bilan.depensesParCategorie.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    if (lignes.isEmpty) {
      return const ListTile(dense: true, title: Text('Aucune dépense.'));
    }
    final max = lignes.first.value.valeur;
    final depasses = {for (final d in bilan.depassements) d.categorie};
    final erreur = Theme.of(context).colorScheme.error;
    return Column(
      children: [
        for (final MapEntry(key: id, value: m) in lignes)
          ListTile(
            dense: true,
            title: Text(
              '${etat.categories[id]?.nom ?? 'Catégorie'}'
              '${depasses.contains(id) ? ' · plafond dépassé' : ''}',
              style: depasses.contains(id) ? TextStyle(color: erreur) : null,
            ),
            subtitle: Padding(
              padding: const EdgeInsets.only(top: 4),
              // Longueur de la barre seulement : aucun montant calculé.
              child: LinearProgressIndicator(
                value: max == 0 ? 0 : m.valeur / max,
                color: depasses.contains(id) ? erreur : null,
              ),
            ),
            trailing: Text(gnf(m)),
          ),
      ],
    );
  }
}

/// Revenus, dépenses et épargne des [periodes] (US-09), en barres groupées,
/// avec le tableau des valeurs exactes pour les lecteurs d'écran.
class GraphiqueMensuel extends StatelessWidget {
  const GraphiqueMensuel({required this.periodes, super.key});

  final List<BilanPeriode> periodes;

  @override
  Widget build(BuildContext context) {
    final couleurs = Theme.of(context).colorScheme;
    final series = <(String, Color, Gnf Function(BilanPeriode))>[
      ('Revenus', couleurs.primary, (p) => p.revenus),
      ('Dépenses', couleurs.error, (p) => p.totalDepenses),
      ('Épargne', couleurs.tertiary, (p) => p.epargne),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 16,
          children: [
            for (final (nom, couleur, _) in series)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(width: 12, height: 12, color: couleur),
                  const SizedBox(width: 4),
                  Text(nom),
                ],
              ),
          ],
        ),
        const SizedBox(height: 8),
        ExcludeSemantics(
          child: SizedBox(
            height: 220,
            child: BarChart(
              BarChartData(
                gridData: const FlGridData(drawVerticalLine: false),
                borderData: FlBorderData(show: false),
                barTouchData: BarTouchData(enabled: false),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(),
                  rightTitles: const AxisTitles(),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 44,
                      getTitlesWidget: (v, meta) => SideTitleWidget(
                        meta: meta,
                        child: Text(
                          montantCourt(v),
                          style: const TextStyle(fontSize: 10),
                        ),
                      ),
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      getTitlesWidget: (v, meta) => SideTitleWidget(
                        meta: meta,
                        child: Text(
                          moisCourt[periodes[v.toInt()].debut.mois - 1],
                          style: const TextStyle(fontSize: 10),
                        ),
                      ),
                    ),
                  ),
                ),
                barGroups: [
                  for (var i = 0; i < periodes.length; i++)
                    BarChartGroupData(
                      x: i,
                      barsSpace: 1,
                      barRods: [
                        for (final (_, couleur, valeur) in series)
                          BarChartRodData(
                            // Hauteur à l'écran seulement (double) ; les
                            // montants restent des entiers GNF.
                            toY: valeur(periodes[i]).valeur.toDouble(),
                            color: couleur,
                            width: 5,
                          ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ),
        ExpansionTile(
          title: const Text('Voir les chiffres'),
          tilePadding: EdgeInsets.zero,
          children: [
            for (final p in periodes.reversed)
              ListTile(
                dense: true,
                title: Text(libellePeriode(p)),
                subtitle: Text(
                  series.map((s) => '${s.$1} ${gnf(s.$3(p))}').join(' · '),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// Graduation d'axe : « 1,5 M », « 800 k », « 0 ».
String montantCourt(double v) {
  final n = v.round();
  if (n.abs() >= 1000000) {
    final dixiemes = (n / 100000).round();
    final entier = dixiemes ~/ 10;
    final reste = (dixiemes % 10).abs();
    return reste == 0 ? '$entier M' : '$entier,$reste M';
  }
  if (n.abs() >= 1000) return '${(n / 1000).round()} k';
  return '$n';
}
