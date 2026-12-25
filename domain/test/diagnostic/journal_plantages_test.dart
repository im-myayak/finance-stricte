import 'package:finance_domain/finance_domain.dart';
import 'package:test/test.dart';

/// Q22 : plantages journalisés localement, sans montants, exportables.
void main() {
  final instant = DateTime.utc(2026, 12, 21, 15);

  RapportPlantage rapport(Object e, [StackTrace? p]) =>
      RapportPlantage.depuis(e, p, instant: instant, origine: 'flutter');

  group('masquage', () {
    test('aucun chiffre ne survit : montants, téléphones, dates', () {
      final r = rapport(
        StateError(
          'Solde 5 000 000 GNF (5\u00A0000\u00A0000) tél. +224 621 00 00 00 '
          'le 2026-12-21, 1.500,50',
        ),
      );
      expect(r.message, isNot(contains(RegExp(r'\d'))));
      expect(r.message, contains('# GNF'));
    });

    test('textes entre guillemets masqués (noms, motifs)', () {
      final r = rapport(
        ArgumentError('compte "Banque Yaya" motif \'loyer\' « Mama »'),
      );
      expect(r.message, isNot(contains('Yaya')));
      expect(r.message, isNot(contains('loyer')));
      expect(r.message, isNot(contains('Mama')));
    });

    test('message tronqué et sur une ligne', () {
      final r = rapport(StateError('a\nb${'x' * 1000}'));
      expect(r.message, isNot(contains('\n')));
      expect(
        r.message.length,
        lessThanOrEqualTo(RapportPlantage.longueurMessageMax + 1),
      );
    });

    test('toString qui lève : message vide, pas de plantage', () {
      expect(rapport(_Hostile()).message, isEmpty);
    });
  });

  group('pile', () {
    test('cadres réduits à fonction (fichier:ligne:colonne)', () {
      final pile = RapportPlantage.nettoyerPile('''
#0      Decideur.decider (package:finance_domain/src/regles/decideur.dart:120:7)
#1      _rootRun (dart:async/zone.dart:1525:13)
#2      main (file:///data/user/0/com.yaya/app/main.dart:8:3)
<asynchronous suspension>
#3      Foo.bar (package:x/y.dart)
Solde du compte : 5 000 000 GNF
#4      ok "Banque" (package:x/y.dart:1:1)
''');
      expect(pile, [
        'Decideur.decider (package:finance_domain/src/regles/decideur.dart:120:7)',
        '_rootRun (dart:async/zone.dart:1525:13)',
        'main (file:main.dart:8:3)',
        '<asynchronous suspension>',
        'Foo.bar (package:x/y.dart)',
      ]);
    });

    test('vraie pile Dart nettoyée', () {
      try {
        throw StateError('x');
      } on StateError catch (e, p) {
        final r = rapport(e, p);
        expect(r.type, 'StateError');
        expect(r.pile, isNotEmpty);
        expect(r.pile.first, contains('journal_plantages_test.dart'));
      }
    });

    test('version obscurcie : ce qu’il faut à flutter symbolize', () {
      const trace = '''*** *** ***
pid: 1234, tid: 5678, name 1.ui
os: android arch: arm64 comp: yes sim: no
build_id: '0a1b2c3d4e5f'
isolate_dso_base: 7a1c000000, vm_dso_base: 7a1c000000
isolate_instructions: 7a1c0a0000, vm_instructions: 7a1c090000
    #00 abs 000000723d6d5f2b virt 00000000001c9f2b _kDartIsolateSnapshotInstructions+0x15ef2b
    #01 abs 000000723d6d4a10 _kDartIsolateSnapshotInstructions+0x15da10
Solde 5000000''';
      final pile = RapportPlantage.nettoyerPile(trace);
      expect(pile, hasLength(7));
      expect(pile.join('\n'), isNot(contains('pid')));
      expect(pile.join('\n'), isNot(contains('Solde')));
    });

    test('au plus 40 cadres', () {
      final trace = [
        for (var i = 0; i < 100; i++) '#$i      f (package:a/b.dart:1:1)',
      ].join('\n');
      expect(RapportPlantage.nettoyerPile(trace), hasLength(40));
    });

    test('sans pile', () {
      expect(rapport(StateError('x')).pile, isEmpty);
    });
  });

  group('journal', () {
    late FichierTexteEnMemoire fichier;
    late JournalPlantages journal;
    setUp(() {
      fichier = FichierTexteEnMemoire();
      journal = JournalPlantages(fichier, capacite: 3);
    });

    test('consigne, relit dans l’ordre, garde les plus récents', () async {
      for (var i = 0; i < 5; i++) {
        await journal.consigner(
          RapportPlantage.depuis(
            StateError('e'),
            null,
            instant: instant.add(Duration(minutes: i)),
            origine: 'zone',
          ),
        );
      }
      final lus = await journal.lire();
      expect(lus, hasLength(3));
      expect(lus.first.instant, instant.add(const Duration(minutes: 2)));
      expect(lus.last.origine, 'zone');
    });

    test('lignes illisibles ignorées ; fichier modifié remasqué', () async {
      fichier.contenu =
          'pas du json\n'
          '{"instant":"2026-12-21T15:00:00.000Z","origine":"flutter",'
          '"type":"StateError","message":"solde 750000","pile":'
          '["f (package:a/b.dart:1:1)","Solde 5000 GNF"]}\n';
      final lus = await journal.lire();
      expect(lus, hasLength(1));
      expect(lus.single.message, 'solde #');
      expect(lus.single.pile, ['f (package:a/b.dart:1:1)']);
    });

    test('export lisible, sans chiffre de montant', () async {
      await journal.consigner(rapport(StateError('Disponible 1 200 000 GNF')));
      final texte = await journal.exporter();
      expect(texte, contains('journal des plantages'));
      expect(texte, contains('StateError'));
      expect(texte, isNot(contains('1 200 000')));
      expect(texte, isNot(contains('200')));
    });

    test('effacer vide le journal', () async {
      await journal.consigner(rapport(StateError('x')));
      await journal.effacer();
      expect(await journal.lire(), isEmpty);
    });

    test('un fichier en panne ne fait jamais planter', () async {
      final j = JournalPlantages(_FichierEnPanne());
      await j.consigner(rapport(StateError('x')));
    });
  });
}

final class _Hostile {
  @override
  String toString() => throw StateError('non');
}

final class _FichierEnPanne implements FichierTexte {
  @override
  Future<String?> lire() => throw StateError('disque');
  @override
  Future<void> ecrire(String c) => throw StateError('disque');
  @override
  Future<void> effacer() => throw StateError('disque');
}
