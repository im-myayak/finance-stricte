import 'dart:convert';
import 'dart:typed_data';

import 'package:finance_data/finance_data.dart';
import 'package:test/test.dart';

String _hex(List<int> o) =>
    o.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

void main() {
  test('vecteur de référence Argon2id v1.3 (phc-winner-argon2)', () async {
    final h = await argon2id(
      utf8.encode('password'),
      utf8.encode('somesalt'),
      const ParametresArgon2id(
        memoireKio: 65536,
        iterations: 2,
        parallelisme: 1,
      ),
    );
    expect(
      _hex(h),
      '09316115d5cf24ed5a15a31a3ba326e5cf32edc24702987c02b6566f61913cf7',
    );
  });

  test(
    'PIN : paramètres OWASP, identifiant stable, sel significatif',
    () async {
      const d = DeriveurPinArgon2id();
      expect(d.parametres, 'argon2id-v19-m19456-t2-p1');
      final sel1 = Uint8List(16);
      final sel2 = Uint8List(16)..[0] = 1;
      final a = await d.deriver('482913', sel1);
      expect(a, hasLength(32));
      expect(await d.deriver('482913', sel1), a);
      expect(await d.deriver('482913', sel2), isNot(a));
      expect(await d.deriver('482914', sel1), isNot(a));
    },
  );

  test('sauvegarde : 64 Mio, 3 passes', () {
    expect(
      ParametresArgon2id.sauvegarde.identifiant,
      'argon2id-v19-m65536-t3-p1',
    );
  });
}
