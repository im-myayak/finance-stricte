import 'dart:math';

import 'package:finance_data/finance_data.dart';
import 'package:test/test.dart';

class CoffreMemoire implements CoffreCles {
  final Map<String, String> valeurs = {};
  int ecritures = 0;

  @override
  Future<String?> lire(String nom) async => valeurs[nom];

  @override
  Future<void> ecrire(String nom, String valeur) async {
    ecritures++;
    valeurs[nom] = valeur;
  }

  @override
  Future<void> supprimer(String nom) async => valeurs.remove(nom);
}

void main() {
  group('CleBase', () {
    test('fait 256 bits et refuse toute autre taille', () {
      expect(CleBase(List.filled(32, 1)).octets.length, 32);
      expect(() => CleBase(List.filled(31, 1)), throwsArgumentError);
      expect(() => CleBase(List.filled(33, 1)), throwsArgumentError);
    });

    test('hexadécimal sur 64 caractères minuscules, aller-retour', () {
      final cle = CleBase(List.generate(32, (i) => i * 7 % 256));
      expect(cle.hex, hasLength(64));
      expect(cle.hex, matches(RegExp(r'^[0-9a-f]{64}$')));
      expect(CleBase.depuisHex(cle.hex).hex, cle.hex);
    });

    test('depuisHex refuse un texte mal formé', () {
      expect(() => CleBase.depuisHex('zz' * 32), throwsFormatException);
      expect(() => CleBase.depuisHex('ab' * 31), throwsFormatException);
    });

    test('toString ne révèle jamais la clé', () {
      final cle = CleBase(List.filled(32, 0xab));
      expect(cle.toString(), isNot(contains('ab' * 4)));
    });

    test('les octets ne sont pas modifiables de l’extérieur', () {
      final source = List.filled(32, 1);
      final cle = CleBase(source);
      source[0] = 9;
      expect(cle.octets[0], 1);
      expect(() => cle.octets[0] = 2, throwsUnsupportedError);
    });
  });

  group('GestionnaireCleBase', () {
    test('crée une clé aléatoire au premier lancement et la stocke', () async {
      final coffre = CoffreMemoire();
      final cle = await GestionnaireCleBase(coffre).obtenirOuCreer();
      expect(coffre.valeurs[GestionnaireCleBase.nomEntree], cle.hex);
      expect(coffre.ecritures, 1);
    });

    test('réutilise la clé existante sans la réécrire', () async {
      final coffre = CoffreMemoire();
      final g = GestionnaireCleBase(coffre);
      final a = await g.obtenirOuCreer();
      final b = await g.obtenirOuCreer();
      expect(b.hex, a.hex);
      expect(coffre.ecritures, 1);
    });

    test('deux installations obtiennent des clés différentes', () async {
      final a = await GestionnaireCleBase(CoffreMemoire()).obtenirOuCreer();
      final b = await GestionnaireCleBase(CoffreMemoire()).obtenirOuCreer();
      expect(a.hex, isNot(b.hex));
    });

    test('utilise le générateur fourni (Random.secure par défaut)', () async {
      final a = await GestionnaireCleBase(
        CoffreMemoire(),
        aleatoire: Random(1),
      ).obtenirOuCreer();
      final b = await GestionnaireCleBase(
        CoffreMemoire(),
        aleatoire: Random(1),
      ).obtenirOuCreer();
      expect(a.hex, b.hex);
    });

    test(
      'une valeur stockée corrompue lève une erreur, sans écraser la clé',
      () async {
        final coffre = CoffreMemoire()
          ..valeurs[GestionnaireCleBase.nomEntree] = 'corrompu';
        await expectLater(
          GestionnaireCleBase(coffre).obtenirOuCreer(),
          throwsA(isA<CleBaseCorrompue>()),
        );
        expect(coffre.valeurs[GestionnaireCleBase.nomEntree], 'corrompu');
        expect(coffre.ecritures, 0);
      },
    );

    test('le message d’erreur ne contient pas la valeur stockée', () {
      expect(const CleBaseCorrompue().toString(), contains('illisible'));
    });
  });
}
