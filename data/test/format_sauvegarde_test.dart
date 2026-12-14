import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:finance_data/finance_data.dart';
import 'package:test/test.dart';

void main() {
  const mdp = 'cheval agrafe pile 42';
  const rapide = ParametresArgon2id.pin; // le minimum accepté à la lecture
  final clair = utf8.encode('{"journal":"5 000 000 GNF"}');

  Future<Uint8List> chiffrer() =>
      EnveloppeSauvegarde.chiffrer(clair, mdp, p: rapide, aleatoire: Random(5));

  test('aller-retour, et le clair n’apparaît pas dans le fichier', () async {
    final f = await chiffrer();
    expect(String.fromCharCodes(f.take(8)), 'FSTRICTE');
    expect(latin1.decode(f), isNot(contains('5 000 000')));
    expect(await EnveloppeSauvegarde.dechiffrer(f, mdp), clair);
  });

  test('deux exports : sel et nonce différents', () async {
    final a = await EnveloppeSauvegarde.chiffrer(clair, mdp, p: rapide);
    final b = await EnveloppeSauvegarde.chiffrer(clair, mdp, p: rapide);
    expect(a.sublist(18, 46), isNot(b.sublist(18, 46)));
  });

  test('mauvais mot de passe : refusé', () async {
    final f = await chiffrer();
    await expectLater(
      EnveloppeSauvegarde.dechiffrer(f, 'cheval agrafe pile 43'),
      throwsA(isA<MotDePasseIncorrect>()),
    );
  });

  test('un octet modifié n’importe où (en-tête compris) : refusé', () async {
    final f = await chiffrer();
    for (final i in [20, 40, 50, f.length - 1]) {
      final g = Uint8List.fromList(f)..[i] ^= 1;
      await expectLater(
        EnveloppeSauvegarde.dechiffrer(g, mdp),
        throwsA(isA<MotDePasseIncorrect>()),
        reason: 'octet $i',
      );
    }
  });

  test('pas une sauvegarde, trop courte, version inconnue', () async {
    final f = await chiffrer();
    Future<void> illisible(Uint8List g) => expectLater(
      EnveloppeSauvegarde.dechiffrer(g, mdp),
      throwsA(isA<SauvegardeIllisible>()),
    );
    await illisible(Uint8List.fromList(utf8.encode('SQLite format 3')));
    await illisible(Uint8List.fromList(f)..[0] = 0);
    await illisible(f.sublist(0, 50));
    await illisible(Uint8List.fromList(f)..[8] = 2);
  });

  test('paramètres piégés (mémoire, passes, parallélisme) : refusés', () async {
    final f = await chiffrer();
    ByteData vue(Uint8List g) => ByteData.sublistView(g);
    final cas = <Uint8List>[
      Uint8List.fromList(f)..buffer.asByteData().setUint32(9, 4 << 20),
      Uint8List.fromList(f)..buffer.asByteData().setUint32(9, 1024),
      Uint8List.fromList(f)..buffer.asByteData().setUint32(13, 1000),
      Uint8List.fromList(f)..buffer.asByteData().setUint32(13, 0),
      Uint8List.fromList(f)..[17] = 0,
      Uint8List.fromList(f)..[17] = 64,
    ];
    for (final g in cas) {
      expect(vue(g).lengthInBytes, f.length);
      await expectLater(
        EnveloppeSauvegarde.dechiffrer(g, mdp),
        throwsA(isA<SauvegardeIllisible>()),
      );
    }
  });

  test('fichier trop gros refusé avant tout calcul', () async {
    await expectLater(
      EnveloppeSauvegarde.dechiffrer(
        Uint8List(EnveloppeSauvegarde.tailleMaximale + 1),
        mdp,
      ),
      throwsA(isA<SauvegardeIllisible>()),
    );
  });

  test('mot de passe : 12 caractères minimum', () async {
    expect(
      () => validerMotDePasseSauvegarde('court'),
      throwsA(isA<MotDePasseTropFaible>()),
    );
    expect(
      () => validerMotDePasseSauvegarde('            '),
      throwsA(isA<MotDePasseTropFaible>()),
    );
    validerMotDePasseSauvegarde('été à Conakry');
    await expectLater(
      EnveloppeSauvegarde.chiffrer(clair, '12345678901', p: rapide),
      throwsA(isA<MotDePasseTropFaible>()),
    );
  });

  test('messages d’erreur sans secret', () {
    expect(const MotDePasseIncorrect().toString(), 'MotDePasseIncorrect');
    expect(const MotDePasseTropFaible().toString(), 'MotDePasseTropFaible');
    expect(const SauvegardeIllisible('x').toString(), contains('x'));
  });
}
