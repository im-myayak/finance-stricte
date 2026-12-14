import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:finance_domain/finance_domain.dart';
import 'package:test/test.dart';

/// Dérivation rapide pour les tests (Argon2id est testé dans `data/`).
final class DeriveurFaux implements DeriveurPin {
  int appels = 0;
  @override
  String get parametres => 'faux-v1';
  @override
  Future<Uint8List> deriver(String pin, Uint8List sel) async {
    appels++;
    return Uint8List.fromList(
      sha256.convert([...sel, ...utf8.encode(pin)]).bytes,
    );
  }
}

final class BiometrieFausse implements CoffreBiometrique {
  bool presente = true;
  bool accepte = true;
  String? jeton;
  @override
  Future<bool> disponible() async => presente;
  @override
  Future<void> enregistrer(String j) async => jeton = j;
  @override
  Future<String?> lire() async => accepte ? jeton : null;
  @override
  Future<void> effacer() async => jeton = null;
}

final class Systeme implements HeureSysteme {
  DateTime t = DateTime.utc(2026, 12, 9, 10);
  @override
  DateTime maintenant() => t;
}

final class SansReseau implements HeureReseau {
  @override
  Future<DateTime?> heureReseau() async => null;
}

void main() {
  late StockageSecuriseEnMemoire stockage;
  late Systeme sys;
  late DeriveurFaux deriveur;
  late BiometrieFausse bio;
  late ServiceAcces acces;

  ServiceAcces nouveau() => ServiceAcces(
    stockage: stockage,
    horloge: HorlogeDeConfiance(
      systeme: sys,
      reseau: SansReseau(),
      stockage: stockage,
      ecartTolere: const Duration(minutes: 10),
      toleranceRecul: const Duration(seconds: 5),
    ),
    deriveur: deriveur,
    biometrie: bio,
    aleatoire: Random(1),
  );

  setUp(() async {
    stockage = StockageSecuriseEnMemoire();
    sys = Systeme();
    deriveur = DeriveurFaux();
    bio = BiometrieFausse();
    acces = nouveau();
    await acces.definirPremierPin('482913');
  });

  Future<ResultatPin> echouer() => acces.verifierPin('000001');

  group('PIN', () {
    test('le bon PIN est accepté, un autre refusé', () async {
      expect(await acces.pinDefini(), isTrue);
      expect(await acces.verifierPin('482913'), isA<PinAccepte>());
      expect(await acces.verifierPin('482914'), isA<PinIncorrect>());
    });

    test('le PIN n’est jamais stocké en clair, sel aléatoire', () async {
      final brut = stockage.valeurs[ServiceAcces.clePin]!;
      expect(brut, isNot(contains('482913')));
      expect(brut.split(r'$'), hasLength(3));
      expect(brut, startsWith('faux-v1\$'));
    });

    test('premier PIN : refuse d’écraser, refuse un PIN faible', () async {
      expect(() => acces.definirPremierPin('135790'), throwsStateError);
      stockage.valeurs.clear();
      expect(
        () => acces.definirPremierPin('123456'),
        throwsA(isA<PinRefuse>()),
      );
      expect(await acces.pinDefini(), isFalse);
    });

    test('sans PIN défini, vérifier est une erreur', () async {
      stockage.valeurs.remove(ServiceAcces.clePin);
      expect(() => acces.verifierPin('482913'), throwsStateError);
    });

    test('valeur stockée illisible ou paramètres inconnus : refusé', () async {
      for (final v in [
        'x',
        'autre\$00\$00',
        'faux-v1\$zz\$00',
        'faux-v1\$\$',
      ]) {
        stockage.valeurs[ServiceAcces.clePin] = v;
        expect(await acces.verifierPin('482913'), isA<PinIncorrect>());
      }
    });

    test('changer le PIN exige l’ancien', () async {
      expect(await acces.changerPin('000001', '135790'), isA<PinIncorrect>());
      expect(await acces.verifierPin('135790'), isA<PinIncorrect>());
      expect(await acces.changerPin('482913', '135790'), isA<PinAccepte>());
      expect(await acces.verifierPin('135790'), isA<PinAccepte>());
      expect(
        () => acces.changerPin('135790', '111111'),
        throwsA(isA<PinRefuse>()),
      );
    });
  });

  group('US-01 : 5 échecs → attente croissante', () {
    test('barème : 30 s au 5e échec, doublé ensuite, plafonné à 1 h', () {
      expect(ServiceAcces.attentePour(4), Duration.zero);
      expect(ServiceAcces.attentePour(5), const Duration(seconds: 30));
      expect(ServiceAcces.attentePour(6), const Duration(minutes: 1));
      expect(ServiceAcces.attentePour(9), const Duration(minutes: 8));
      expect(ServiceAcces.attentePour(11), const Duration(minutes: 32));
      expect(ServiceAcces.attentePour(12), const Duration(hours: 1));
      expect(ServiceAcces.attentePour(500), const Duration(hours: 1));
    });

    test('4 échecs : pas d’attente, essais restants décomptés', () async {
      for (var i = 4; i >= 1; i--) {
        final r = await echouer() as PinIncorrect;
        expect(r.essaisAvantAttente, i);
        expect(r.bloqueJusqua, isNull);
      }
      expect(await acces.blocageEnCours(), isNull);
    });

    test(
      '5e échec : 30 s pendant lesquelles même le bon PIN est ignoré',
      () async {
        for (var i = 0; i < 4; i++) {
          await echouer();
        }
        final r = await echouer() as PinIncorrect;
        expect(r.essaisAvantAttente, 0);
        expect(r.bloqueJusqua, sys.t.add(const Duration(seconds: 30)));
        final n = deriveur.appels;
        expect(await acces.verifierPin('482913'), isA<AccesBloque>());
        expect(deriveur.appels, n, reason: 'aucun calcul pendant l’attente');
        sys.t = sys.t.add(const Duration(seconds: 30));
        expect(await acces.verifierPin('482913'), isA<PinAccepte>());
      },
    );

    test('l’attente croît à chaque nouvel échec', () async {
      for (var i = 0; i < 5; i++) {
        await echouer();
      }
      sys.t = sys.t.add(const Duration(seconds: 30));
      final r = await echouer() as PinIncorrect;
      expect(r.bloqueJusqua, sys.t.add(const Duration(minutes: 1)));
    });

    test('le compteur survit au redémarrage', () async {
      for (var i = 0; i < 5; i++) {
        await echouer();
      }
      acces = nouveau();
      expect(await acces.blocageEnCours(), isA<AccesBloque>());
    });

    test('un succès remet le compteur à zéro', () async {
      for (var i = 0; i < 4; i++) {
        await echouer();
      }
      await acces.verifierPin('482913');
      final r = await echouer() as PinIncorrect;
      expect(r.essaisAvantAttente, 4);
    });

    test('l’échec est compté avant le calcul (app tuée pendant)', () async {
      final lent = _DeriveurQuiPlante();
      final a = ServiceAcces(
        stockage: stockage,
        horloge: HorlogeDeConfiance(
          systeme: sys,
          reseau: SansReseau(),
          stockage: stockage,
          ecartTolere: const Duration(minutes: 10),
          toleranceRecul: const Duration(seconds: 5),
        ),
        deriveur: lent,
      );
      stockage.valeurs[ServiceAcces.clePin] = 'plante\$00\$00';
      await expectLater(a.verifierPin('482913'), throwsStateError);
      expect(stockage.valeurs[ServiceAcces.cleEchecs], '1');
    });

    test('reculer l’heure ne raccourcit pas l’attente', () async {
      for (var i = 0; i < 5; i++) {
        await echouer();
      }
      sys.t = sys.t.subtract(const Duration(days: 1));
      expect(await acces.verifierPin('482913'), isA<AccesBloque>());
    });

    test('heure reculée hors attente : le bon PIN passe quand même', () async {
      await acces.verifierPin('482913');
      sys.t = sys.t.subtract(const Duration(days: 1));
      expect(await acces.verifierPin('482913'), isA<PinAccepte>());
    });
  });

  group('Biométrie (option)', () {
    test('activée : déverrouille quand la biométrie libère le jeton', () async {
      expect(await acces.biometrieDisponible(), isTrue);
      expect(await acces.biometrieActive(), isFalse);
      await acces.activerBiometrie();
      expect(await acces.biometrieActive(), isTrue);
      expect(stockage.valeurs[ServiceAcces.cleBiometrie], isNot(bio.jeton));
      expect(await acces.deverrouillerParBiometrie(), isTrue);
    });

    test('biométrie refusée ou annulée : pas d’accès', () async {
      await acces.activerBiometrie();
      bio.accepte = false;
      expect(await acces.deverrouillerParBiometrie(), isFalse);
    });

    test('jeton remplacé dans le coffre : pas d’accès', () async {
      await acces.activerBiometrie();
      bio.jeton = 'autre';
      expect(await acces.deverrouillerParBiometrie(), isFalse);
    });

    test('non activée ou indisponible', () async {
      expect(await acces.deverrouillerParBiometrie(), isFalse);
      bio.presente = false;
      expect(acces.activerBiometrie, throwsStateError);
      final sansBio = ServiceAcces(
        stockage: stockage,
        horloge: HorlogeDeConfiance(
          systeme: sys,
          reseau: SansReseau(),
          stockage: stockage,
          ecartTolere: const Duration(minutes: 10),
          toleranceRecul: const Duration(seconds: 5),
        ),
        deriveur: deriveur,
      );
      expect(await sansBio.biometrieDisponible(), isFalse);
      expect(await sansBio.biometrieActive(), isFalse);
      expect(await sansBio.deverrouillerParBiometrie(), isFalse);
    });

    test('un succès biométrique lève l’attente', () async {
      await acces.activerBiometrie();
      for (var i = 0; i < 5; i++) {
        await echouer();
      }
      expect(await acces.deverrouillerParBiometrie(), isTrue);
      expect(await acces.blocageEnCours(), isNull);
    });

    test('désactivation : jeton et empreinte effacés', () async {
      await acces.activerBiometrie();
      await acces.desactiverBiometrie();
      expect(bio.jeton, isNull);
      expect(await acces.biometrieActive(), isFalse);
    });
  });

  group('Q16 : PIN oublié', () {
    EntreeJournal preuve(int seq, {String type = Ev.pinReinitialise}) =>
        EntreeJournal(
          sequence: seq,
          horodatage: sys.t,
          type: type,
          donnees: const {'contact': 'mama', 'pas': 1},
          macPrecedent: Uint8List(32),
          mac: Uint8List(32),
        );

    test('nouveau PIN avec la preuve du moteur, attente levée', () async {
      for (var i = 0; i < 5; i++) {
        await echouer();
      }
      await acces.reinitialiserPin('135790', preuve(7));
      expect(await acces.verifierPin('135790'), isA<PinAccepte>());
      expect(await acces.verifierPin('482913'), isA<PinIncorrect>());
    });

    test('une preuve ne sert qu’une fois', () async {
      await acces.reinitialiserPin('135790', preuve(7));
      expect(
        () => acces.reinitialiserPin('246802', preuve(7)),
        throwsArgumentError,
      );
      expect(
        () => acces.reinitialiserPin('246802', preuve(3)),
        throwsArgumentError,
      );
    });

    test('une autre entrée du journal n’est pas une preuve', () async {
      expect(
        () => acces.reinitialiserPin('135790', preuve(7, type: Ev.depense)),
        throwsArgumentError,
      );
    });

    test('nouveau PIN faible refusé, preuve non consommée', () async {
      await expectLater(
        acces.reinitialiserPin('000000', preuve(7)),
        throwsA(isA<PinRefuse>()),
      );
      await acces.reinitialiserPin('135790', preuve(7));
    });

    test('effacement : accès supprimé, Q17 et horloge conservés', () async {
      await acces.activerBiometrie();
      stockage.valeurs[MoteurRegles.cleTrimestreUrgence] = '2026-T4';
      stockage.valeurs[HorlogeDeConfiance.cleMaxVue] = '1';
      await acces.effacer();
      expect(await acces.pinDefini(), isFalse);
      expect(await acces.biometrieActive(), isFalse);
      expect(stockage.valeurs[MoteurRegles.cleTrimestreUrgence], '2026-T4');
      expect(stockage.valeurs[HorlogeDeConfiance.cleMaxVue], isNotNull);
    });
  });
}

final class _DeriveurQuiPlante implements DeriveurPin {
  @override
  String get parametres => 'plante';
  @override
  Future<Uint8List> deriver(String pin, Uint8List sel) =>
      Future.error(StateError('app tuée'));
}
