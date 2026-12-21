import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';

/// Choix et enregistrement de fichiers par le sélecteur du système.
abstract interface class SelecteurFichiers {
  /// Octets du fichier choisi, ou `null` si annulé.
  Future<Uint8List?> choisir();

  /// `true` si le fichier a été enregistré là où l'utilisateur l'a voulu.
  Future<bool> enregistrer(
    String nom,
    Uint8List octets, {
    String titre = 'Enregistrer la sauvegarde',
  });
}

final class SelecteurFichiersSysteme implements SelecteurFichiers {
  const SelecteurFichiersSysteme();

  @override
  Future<Uint8List?> choisir() async {
    final fichiers = await FilePicker.pickFiles(
      dialogTitle: 'Choisir une sauvegarde',
    );
    if (fichiers.isEmpty) return null;
    final f = fichiers.single;
    final taille = await f.length();
    // Bien au-delà d'une sauvegarde réelle : on refuse sans tout charger.
    if (taille != null && taille > 64 * 1024 * 1024) return Uint8List(0);
    return f.readAsBytes();
  }

  @override
  Future<bool> enregistrer(
    String nom,
    Uint8List octets, {
    String titre = 'Enregistrer la sauvegarde',
  }) async {
    final uri = await FilePicker.saveFile(
      fileName: nom,
      bytes: octets,
      dialogTitle: titre,
    );
    return uri != null;
  }
}
