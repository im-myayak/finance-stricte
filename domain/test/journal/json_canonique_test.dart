import 'package:finance_domain/finance_domain.dart';
import 'package:test/test.dart';

void main() {
  group('jsonCanonique', () {
    test('trie les clés, sans espaces', () {
      expect(
        jsonCanonique({'b': 1, 'a': 'x', 'c': null}),
        '{"a":"x","b":1,"c":null}',
      );
    });

    test("l'ordre d'insertion ne change pas les octets", () {
      expect(jsonCanonique({'z': 1, 'a': 2}), jsonCanonique({'a': 2, 'z': 1}));
    });

    test('imbrication, listes, booléens, échappement', () {
      expect(
        jsonCanonique({
          'l': [
            true,
            false,
            {'y': 1, 'x': 'é"'},
          ],
        }),
        '{"l":[true,false,{"x":"é\\"","y":1}]}',
      );
    });

    test('int64 extrêmes exacts', () {
      expect(jsonCanonique(0x7FFFFFFFFFFFFFFF), '9223372036854775807');
      expect(jsonCanonique(-0x8000000000000000), '-9223372036854775808');
    });

    test('refuse les double (aucun montant à virgule au journal)', () {
      expect(() => jsonCanonique({'m': 1.5}), throwsArgumentError);
      expect(() => jsonCanonique(DateTime(2026)), throwsArgumentError);
    });
  });
}
