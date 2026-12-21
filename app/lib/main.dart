import 'package:finance_domain/finance_domain.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'src/application.dart';
import 'src/fournisseurs.dart';
import 'src/plantages.dart';
import 'src/plateforme/cablage.dart' as plateforme;

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final plantages = JournalPlantages(plateforme.creerFichierPlantages());
  installerCapturePlantages(plantages);
  runApp(
    ProviderScope(
      overrides: [journalPlantagesProvider.overrideWithValue(plantages)],
      child: const ApplicationFinance(),
    ),
  );
}
