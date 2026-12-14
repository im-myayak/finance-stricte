const _mois = [
  'janvier',
  'février',
  'mars',
  'avril',
  'mai',
  'juin',
  'juillet',
  'août',
  'septembre',
  'octobre',
  'novembre',
  'décembre',
];

/// « 9 décembre 2026 à 10 h 05 ». La Guinée est en UTC toute l'année.
String formaterDateHeure(DateTime t) {
  final u = t.toUtc();
  final mm = u.minute.toString().padLeft(2, '0');
  return '${u.day} ${_mois[u.month - 1]} ${u.year} à ${u.hour} h $mm';
}

/// « 2026-12-09 », pour les noms de fichier.
String dateIso(DateTime t) => t.toUtc().toIso8601String().substring(0, 10);

const moisCourt = [
  'janv.',
  'févr.',
  'mars',
  'avr.',
  'mai',
  'juin',
  'juil.',
  'août',
  'sept.',
  'oct.',
  'nov.',
  'déc.',
];
