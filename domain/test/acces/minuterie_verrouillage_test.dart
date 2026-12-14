import 'package:finance_domain/finance_domain.dart';
import 'package:test/test.dart';

void main() {
  late Duration t;
  late MinuterieVerrouillage m;
  setUp(() {
    t = Duration.zero;
    m = MinuterieVerrouillage(monotone: () => t);
  });

  test('US-01 : verrouille après 60 s en arrière-plan', () {
    m.arrierePlan();
    t += const Duration(seconds: 60);
    expect(m.premierPlan(), isTrue);
  });

  test('ne verrouille pas avant 60 s', () {
    m.arrierePlan();
    t += const Duration(seconds: 59);
    expect(m.premierPlan(), isFalse);
  });

  test('premier plan sans arrière-plan : rien', () {
    expect(m.premierPlan(), isFalse);
  });

  test('plusieurs passages en arrière-plan : le premier compte', () {
    m.arrierePlan();
    t += const Duration(seconds: 40);
    m.arrierePlan(); // inactive puis hidden
    t += const Duration(seconds: 25);
    expect(m.premierPlan(), isTrue);
  });

  test('le retour au premier plan remet la minuterie à zéro', () {
    m.arrierePlan();
    t += const Duration(seconds: 30);
    expect(m.premierPlan(), isFalse);
    m.arrierePlan();
    t += const Duration(seconds: 30);
    expect(m.premierPlan(), isFalse);
  });

  test('horloge monotone par défaut', () {
    final d = MinuterieVerrouillage(delai: Duration.zero)..arrierePlan();
    expect(d.premierPlan(), isTrue);
    expect(d.delai, Duration.zero);
  });
}
