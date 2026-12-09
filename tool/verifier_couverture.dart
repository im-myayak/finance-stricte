// Vérifie qu'un fichier lcov atteint le seuil de couverture des lignes.
// Les fichiers générés (*.g.dart) sont exclus.
// Usage : dart run tool/verifier_couverture.dart <lcov.info> <seuil %>
import 'dart:io';

void main(List<String> args) {
  if (args.length != 2) {
    stderr.writeln('Usage : verifier_couverture.dart <lcov.info> <seuil>');
    exit(64);
  }
  final seuil = double.parse(args[1]);
  var trouvees = 0;
  var couvertes = 0;
  var genere = false;
  for (final ligne in File(args[0]).readAsLinesSync()) {
    if (ligne.startsWith('SF:')) genere = ligne.endsWith('.g.dart');
    if (genere) continue;
    if (ligne.startsWith('LF:')) trouvees += int.parse(ligne.substring(3));
    if (ligne.startsWith('LH:')) couvertes += int.parse(ligne.substring(3));
  }
  if (trouvees == 0) {
    stderr.writeln('Aucune ligne mesurée dans ${args[0]}');
    exit(1);
  }
  final taux = 100 * couvertes / trouvees;
  stdout.writeln(
    'Couverture ${args[0]} : ${taux.toStringAsFixed(1)} % ($couvertes/$trouvees), seuil $seuil %',
  );
  if (taux < seuil) exit(1);
}
