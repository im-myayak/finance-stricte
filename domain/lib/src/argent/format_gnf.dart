import 'gnf.dart';

/// Espace insécable : séparateur de milliers et avant « GNF » (ADR 0004).
const String _espace = ' ';
const String _moinsTypo = '−';

/// Formate un montant comme dans le cahier des charges : « 5 000 000 GNF ».
///
/// Séparateurs en espace insécable (pas de retour à la ligne au milieu d'un
/// montant), signe moins typographique, jamais de décimales.
String formaterGnf(Gnf montant, {bool avecUnite = true}) {
  final v = montant.valeur;
  // `abs()` déborde sur int64 min : on passe par la chaîne.
  final chiffres = v.toString().replaceFirst('-', '');
  final b = StringBuffer();
  if (v < 0) b.write(_moinsTypo);
  final premier = chiffres.length % 3 == 0 ? 3 : chiffres.length % 3;
  b.write(chiffres.substring(0, premier));
  for (var i = premier; i < chiffres.length; i += 3) {
    b
      ..write(_espace)
      ..write(chiffres.substring(i, i + 3));
  }
  if (avecUnite) b.write('${_espace}GNF');
  return b.toString();
}

final RegExp _saisie = RegExp(r'^([-−])?(\d+)$');
final RegExp _espaces = RegExp('[   ]');
final RegExp _unite = RegExp(r'\s*gnf$', caseSensitive: false);

/// Lit un montant saisi (« 5 000 000 », « 1 500 GNF », « −1 500 »).
///
/// Renvoie `null` pour toute saisie invalide : décimales, lettres, vide,
/// signe « + », espace après le signe, ou valeur hors int64.
Gnf? analyserMontantGnf(String saisie) {
  var t = saisie.trim().replaceFirst(_unite, '').trim();
  if (t.isEmpty) return null;
  // Un signe suivi d'un espace (« - 5 ») est refusé.
  if (RegExp('^[-−][   ]').hasMatch(t)) return null;
  t = t.replaceAll(_espaces, '');
  final m = _saisie.firstMatch(t);
  if (m == null) return null;
  final texte = '${m.group(1) == null ? '' : '-'}${m.group(2)}';
  final v = int.tryParse(texte);
  if (v == null) return null;
  // int.tryParse accepte des chaînes qui débordent sur certaines plateformes :
  // on vérifie l'aller-retour.
  if (v.toString() != texte.replaceFirst(RegExp(r'^(-?)0+(?=\d)'), r'$1')) {
    return null;
  }
  return Gnf(v);
}
