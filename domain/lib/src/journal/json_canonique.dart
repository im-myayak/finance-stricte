import 'dart:convert';

/// Sérialisation JSON canonique des données d'une entrée du journal.
///
/// La même valeur donne toujours les mêmes octets : clés triées par ordre
/// des unités de code UTF-16, aucun espace, entiers seulement. C'est la
/// condition pour que le MAC d'une entrée soit vérifiable à la relecture.
///
/// Types admis : `null`, `bool`, `int`, `String`, `List`, `Map<String, …>`.
/// Un `double` est refusé : aucun montant à virgule ne doit entrer au journal.
String jsonCanonique(Object? valeur) {
  final tampon = StringBuffer();
  _ecrire(valeur, tampon);
  return tampon.toString();
}

void _ecrire(Object? v, StringBuffer t) {
  switch (v) {
    case null:
      t.write('null');
    case bool():
      t.write(v ? 'true' : 'false');
    case int():
      t.write(v.toString());
    case String():
      t.write(jsonEncode(v));
    case List<Object?>():
      t.write('[');
      for (var i = 0; i < v.length; i++) {
        if (i > 0) t.write(',');
        _ecrire(v[i], t);
      }
      t.write(']');
    case Map<String, Object?>():
      final cles = v.keys.toList()..sort();
      t.write('{');
      for (var i = 0; i < cles.length; i++) {
        if (i > 0) t.write(',');
        t.write(jsonEncode(cles[i]));
        t.write(':');
        _ecrire(v[cles[i]], t);
      }
      t.write('}');
    default:
      throw ArgumentError('Type non admis dans le journal : ${v.runtimeType}');
  }
}
