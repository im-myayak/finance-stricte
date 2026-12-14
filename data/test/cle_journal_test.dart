import 'dart:math';

import 'package:finance_data/finance_data.dart';
import 'package:finance_domain/finance_domain.dart';
import 'package:test/test.dart';

import 'cle_base_test.dart' show CoffreMemoire;

void main() {
  late CoffreMemoire coffre;
  setUp(() => coffre = CoffreMemoire());

  test('créée au premier lancement (256 bits), puis relue', () async {
    final g = GestionnaireCleJournal(coffre, aleatoire: Random(3));
    final cle = await g.obtenirOuCreer();
    expect(cle, hasLength(32));
    expect(coffre.valeurs[GestionnaireCleJournal.nomEntree], hex(cle));
    expect(await GestionnaireCleJournal(coffre).obtenirOuCreer(), cle);
    expect(coffre.ecritures, 1);
  });

  test('illisible : erreur, jamais écrasée', () async {
    coffre.valeurs[GestionnaireCleJournal.nomEntree] = 'abîmée';
    await expectLater(
      GestionnaireCleJournal(coffre).obtenirOuCreer(),
      throwsA(isA<CleJournalCorrompue>()),
    );
    expect(coffre.valeurs[GestionnaireCleJournal.nomEntree], 'abîmée');
    expect(const CleJournalCorrompue().toString(), isNot(contains('abîmée')));
  });

  test('signataire adossé à la clé du coffre', () async {
    final g = GestionnaireCleJournal(coffre);
    final s = await g.signataire();
    expect(s, isA<SignataireHmacSha256>());
    expect(s.toString(), contains('***'));
  });

  test('remplacement (restauration) : 32 octets exigés', () async {
    final g = GestionnaireCleJournal(coffre);
    await g.remplacer(List.filled(32, 7));
    expect(await g.obtenirOuCreer(), List.filled(32, 7));
    expect(() => g.remplacer(List.filled(31, 7)), throwsArgumentError);
  });
}
