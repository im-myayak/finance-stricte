import 'dart:io';

import 'package:finance_domain/finance_domain.dart';
import 'package:path_provider/path_provider.dart';

import 'securite_plateforme.dart';

/// Q22 : `plantages.jsonl` dans le dossier de support de l'app.
final class FichierPlantages implements FichierTexte {
  FichierPlantages({SecuritePlateforme? securite})
    : _securite = securite ?? const SecuritePlateformeNative();

  final SecuritePlateforme _securite;
  File? _f;

  Future<File> _fichier() async => _f ??= File(
    '${(await getApplicationSupportDirectory()).path}/plantages.jsonl',
  );

  @override
  Future<String?> lire() async {
    final f = await _fichier();
    return await f.exists() ? f.readAsString() : null;
  }

  @override
  Future<void> ecrire(String contenu) async {
    final f = await _fichier();
    await f.writeAsString(contenu, flush: true);
    await _securite.exclureDeLaSauvegarde(f.path);
  }

  @override
  Future<void> effacer() async {
    final f = await _fichier();
    if (await f.exists()) await f.delete();
  }
}
