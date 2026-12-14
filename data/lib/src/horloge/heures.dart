import 'package:finance_domain/finance_domain.dart';

/// Heure du système (modifiable par l'utilisateur).
final class HeureSystemeLocale implements HeureSysteme {
  const HeureSystemeLocale();

  @override
  DateTime maintenant() => DateTime.now().toUtc();
}

const _mois = {
  'Jan': 1, 'Feb': 2, 'Mar': 3, 'Apr': 4, 'May': 5, 'Jun': 6, //
  'Jul': 7, 'Aug': 8, 'Sep': 9, 'Oct': 10, 'Nov': 11, 'Dec': 12,
};

/// Date HTTP (RFC 9110, IMF-fixdate) : `Sun, 06 Nov 1994 08:49:37 GMT`.
/// `HttpDate` vit dans `dart:io`, absent du web.
DateTime? lireDateHttp(String s) {
  final m = RegExp(
    r'^[A-Z][a-z]{2}, (\d{2}) ([A-Z][a-z]{2}) (\d{4}) (\d{2}):(\d{2}):(\d{2}) GMT$',
  ).firstMatch(s.trim());
  final mois = _mois[m?.group(2)];
  if (m == null || mois == null) return null;
  int g(int i) => int.parse(m.group(i)!);
  return DateTime.utc(g(3), mois, g(1), g(4), g(5), g(6));
}
