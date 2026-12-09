import 'dart:typed_data';

import 'package:finance_domain/finance_domain.dart';
import 'package:test/test.dart';

final _cle = List<int>.generate(32, (i) => i);
final _t0 = DateTime.utc(2026, 12, 9, 10);

Future<(RegistreJournal, StockageJournalEnMemoire)> _registre({
  List<int>? cle,
}) async {
  final stockage = StockageJournalEnMemoire();
  final r = RegistreJournal(stockage, SignataireHmacSha256(cle ?? _cle));
  await r.ouvrir();
  return (r, stockage);
}

Future<void> _inscrire(RegistreJournal r, int n, {DateTime? a}) async {
  for (var i = 0; i < n; i++) {
    await r.inscrire([
      OperationAInscrire('depense_saisie', {'montant': 1000 * (i + 1)}),
    ], (a ?? _t0).add(Duration(minutes: i)));
  }
}

EntreeJournal _copie(
  EntreeJournal e, {
  int? sequence,
  Map<String, Object?>? donnees,
  Uint8List? macPrecedent,
  Uint8List? mac,
  DateTime? horodatage,
  String? type,
}) => EntreeJournal(
  sequence: sequence ?? e.sequence,
  horodatage: horodatage ?? e.horodatage,
  type: type ?? e.type,
  donnees: donnees ?? e.donnees,
  macPrecedent: macPrecedent ?? e.macPrecedent,
  mac: mac ?? e.mac,
);

void main() {
  group('Registre : inscription et chaînage', () {
    test(
      'séquences à partir de 1, chaque entrée chaînée à la précédente',
      () async {
        final (r, s) = await _registre();
        await _inscrire(r, 3);
        expect(s.brut.map((e) => e.sequence), [1, 2, 3]);
        expect(s.brut[0].macPrecedent, macOrigine);
        expect(s.brut[1].macPrecedent, s.brut[0].mac);
        expect(s.brut[2].macPrecedent, s.brut[1].mac);
        expect(r.derniereSequence, 3);
        expect(await r.verifier(), isA<JournalIntegre>());
      },
    );

    test('un lot est inscrit en bloc, même horodatage', () async {
      final (r, s) = await _registre();
      final lot = await r.inscrire([
        const OperationAInscrire('a', {}),
        const OperationAInscrire('b', {}),
      ], _t0);
      expect(lot.map((e) => e.sequence), [1, 2]);
      expect(s.brut, hasLength(2));
    });

    test('écritures concurrentes sérialisées', () async {
      final (r, s) = await _registre();
      await Future.wait([
        for (var i = 0; i < 10; i++)
          r.inscrire([
            OperationAInscrire('x', {'i': i}),
          ], _t0),
      ]);
      expect(s.brut.map((e) => e.sequence), List.generate(10, (i) => i + 1));
      expect(await r.verifier(), isA<JournalIntegre>());
    });

    test(
      'refuse un horodatage non UTC ou antérieur à la dernière entrée',
      () async {
        final (r, _) = await _registre();
        await _inscrire(r, 1);
        expect(
          () => r.inscrire([const OperationAInscrire('x', {})], DateTime(2026)),
          throwsArgumentError,
        );
        expect(
          () => r.inscrire([
            const OperationAInscrire('x', {}),
          ], _t0.subtract(const Duration(seconds: 1))),
          throwsArgumentError,
        );
      },
    );

    test("refuse d'écrire avant ouverture", () async {
      final r = RegistreJournal(
        StockageJournalEnMemoire(),
        SignataireHmacSha256(_cle),
      );
      expect(
        () => r.inscrire([const OperationAInscrire('x', {})], _t0),
        throwsStateError,
      );
    });

    test('rouvrir un journal existant reprend la chaîne', () async {
      final (r, s) = await _registre();
      await _inscrire(r, 2);
      final r2 = RegistreJournal(s, SignataireHmacSha256(_cle));
      await r2.ouvrir();
      expect(r2.derniereSequence, 2);
      await _inscrire(r2, 1, a: _t0.add(const Duration(hours: 1)));
      expect(s.brut[2].macPrecedent, s.brut[1].mac);
      expect(await r2.verifier(), isA<JournalIntegre>());
      expect(await r2.lireTout().length, 3);
    });

    test(
      'le stockage refuse un lot qui ne suit pas la dernière séquence',
      () async {
        final s = StockageJournalEnMemoire();
        final (r, src) = await _registre();
        await _inscrire(r, 2);
        expect(
          () => s.ajouter([src.brut[1]]),
          throwsA(isA<SequenceInattendue>()),
        );
        expect(
          const SequenceInattendue(1, 2).toString(),
          contains('attendue 1'),
        );
      },
    );
  });

  group('Registre : altération détectée (R5)', () {
    late RegistreJournal r;
    late StockageJournalEnMemoire s;

    setUp(() async {
      (r, s) = await _registre();
      await _inscrire(r, 5);
    });

    Future<JournalRompu> rompu() async {
      final res = await r.verifier();
      expect(res, isA<JournalRompu>());
      return res as JournalRompu;
    }

    test('montant modifié → MAC invalide', () async {
      s.brut[2] = _copie(s.brut[2], donnees: {'montant': 1});
      final res = await rompu();
      expect(res.sequence, 3);
      expect(res.cause, CauseRupture.macInvalide);
    });

    test('type modifié → MAC invalide', () async {
      s.brut[0] = _copie(s.brut[0], type: 'revenu_saisi');
      expect((await rompu()).cause, CauseRupture.macInvalide);
    });

    test(
      'chaîne entière recalculée avec une autre clé → MAC invalide',
      () async {
        // Un attaquant qui écrit dans la base mais n'a pas la clé HMAC.
        final (faux, sf) = await _registre(cle: List.filled(32, 7));
        await _inscrire(faux, 5);
        s.brut
          ..clear()
          ..addAll(sf.brut);
        expect((await rompu()).cause, CauseRupture.macInvalide);
      },
    );

    test('entrée supprimée au milieu → séquence discontinue', () async {
      s.brut.removeAt(2);
      final res = await rompu();
      expect(res.sequence, 3);
      expect(res.cause, CauseRupture.sequenceDiscontinue);
    });

    test('entrée supprimée puis renumérotée → MAC invalide', () async {
      s.brut.removeAt(2);
      s.brut[2] = _copie(s.brut[2], sequence: 3);
      expect((await rompu()).cause, CauseRupture.macInvalide);
    });

    test(
      'macPrecedent remplacé (entrée re-signée par la clé) → chaînage rompu',
      () async {
        // Simule une entrée valide en soi mais insérée hors chaîne.
        final sig = SignataireHmacSha256(_cle);
        final e = s.brut[3];
        final octets = EntreeJournal.octetsASigner(
          e.sequence,
          e.horodatage,
          e.type,
          e.donnees,
          s.brut[0].mac,
        );
        s.brut[3] = _copie(
          e,
          macPrecedent: s.brut[0].mac,
          mac: await sig.signer(octets),
        );
        final res = await rompu();
        expect(res.sequence, 4);
        expect(res.cause, CauseRupture.chainageRompu);
      },
    );

    test('horodatage reculé (entrée re-signée) → détecté', () async {
      final sig = SignataireHmacSha256(_cle);
      final e = s.brut[4];
      final ts = _t0.subtract(const Duration(days: 1));
      final octets = EntreeJournal.octetsASigner(
        e.sequence,
        ts,
        e.type,
        e.donnees,
        e.macPrecedent,
      );
      s.brut[4] = _copie(e, horodatage: ts, mac: await sig.signer(octets));
      expect((await rompu()).cause, CauseRupture.horodatageRecule);
    });

    test('ouvrir un journal rompu lève JournalCorrompu', () async {
      s.brut[1] = _copie(s.brut[1], donnees: {'montant': 0});
      final r2 = RegistreJournal(s, SignataireHmacSha256(_cle));
      await expectLater(r2.ouvrir(), throwsA(isA<JournalCorrompu>()));
      expect(
        const JournalCorrompu(JournalRompu(2, CauseRupture.macInvalide))
            .toString(),
        contains('macInvalide'),
      );
    });
  });

  group('Registre : points de contrôle', () {
    test('vérification incrémentale depuis un point signé', () async {
      final (r, s) = await _registre();
      await _inscrire(r, 3);
      final pdc = await r.pointDeControle();
      expect(pdc.sequence, 3);
      await _inscrire(r, 2, a: _t0.add(const Duration(hours: 1)));
      final r2 = RegistreJournal(s, SignataireHmacSha256(_cle));
      final res = await r2.verifier(depuis: pdc);
      expect(res, isA<JournalIntegre>());
      expect((res as JournalIntegre).derniereSequence, 5);
    });

    test('sérialisation aller-retour', () async {
      final (r, _) = await _registre();
      await _inscrire(r, 2);
      final pdc = await r.pointDeControle();
      final relu = PointDeControle.deserialiser(pdc.serialiser())!;
      expect(relu.sequence, 2);
      expect(relu.mac, pdc.mac);
      expect(relu.signature, pdc.signature);
      expect(PointDeControle.deserialiser('x'), isNull);
      expect(PointDeControle.deserialiser('a:00:00'), isNull);
      expect(PointDeControle.deserialiser('1:0g:00'), isNull);
      expect(PointDeControle.deserialiser('1:000:00'), isNull);
    });

    test('point de contrôle forgé → invalide', () async {
      final (r, s) = await _registre();
      await _inscrire(r, 3);
      final pdc = await r.pointDeControle();
      final faux = PointDeControle(pdc.sequence, pdc.mac, Uint8List(32));
      final r2 = RegistreJournal(s, SignataireHmacSha256(_cle));
      expect(
        ((await r2.verifier(depuis: faux)) as JournalRompu).cause,
        CauseRupture.pointDeControleInvalide,
      );
    });

    test('journal tronqué sous le point de contrôle → détecté', () async {
      final (r, s) = await _registre();
      await _inscrire(r, 4);
      final pdc = await r.pointDeControle();
      s.brut.removeRange(2, 4);
      final r2 = RegistreJournal(s, SignataireHmacSha256(_cle));
      expect(
        ((await r2.verifier(depuis: pdc)) as JournalRompu).cause,
        CauseRupture.tronque,
      );
    });

    test("entrée d'ancrage remplacée → chaînage rompu", () async {
      final (r, s) = await _registre();
      await _inscrire(r, 3);
      final pdc = await r.pointDeControle();
      s.brut[2] = _copie(s.brut[2], mac: Uint8List(32));
      final r2 = RegistreJournal(s, SignataireHmacSha256(_cle));
      expect(
        ((await r2.verifier(depuis: pdc)) as JournalRompu).cause,
        CauseRupture.chainageRompu,
      );
    });
    test(
      "contenu de l'ancre réécrit en gardant son MAC → MAC invalide",
      () async {
        final (r, s) = await _registre();
        await _inscrire(r, 3);
        final pdc = await r.pointDeControle();
        s.brut[2] = _copie(s.brut[2], donnees: {'montant': 1});
        final r2 = RegistreJournal(s, SignataireHmacSha256(_cle));
        expect(
          ((await r2.verifier(depuis: pdc)) as JournalRompu).cause,
          CauseRupture.macInvalide,
        );
      },
    );

    test('vérification complète : entrée ancienne altérée détectée', () async {
      final (r, s) = await _registre();
      await _inscrire(r, 4);
      final pdc = await r.pointDeControle();
      s.brut[0] = _copie(s.brut[0], donnees: {'montant': 1});
      final r2 = RegistreJournal(s, SignataireHmacSha256(_cle));
      expect(
        await r2.verifier(depuis: pdc),
        isA<JournalIntegre>(),
        reason: 'mode incrémental : seule la fin est revérifiée',
      );
      final r3 = RegistreJournal(s, SignataireHmacSha256(_cle));
      final res = await r3.verifier(depuis: pdc, complet: true);
      expect((res as JournalRompu).cause, CauseRupture.macInvalide);
      expect(res.sequence, 1);
    });

    test('vérification complète avec point de contrôle intègre', () async {
      final (r, s) = await _registre();
      await _inscrire(r, 3);
      final pdc = await r.pointDeControle();
      await _inscrire(r, 1, a: _t0.add(const Duration(hours: 1)));
      final r2 = RegistreJournal(s, SignataireHmacSha256(_cle));
      await r2.ouvrir(depuis: pdc, complet: true);
      expect(r2.derniereSequence, 4);
    });
  });

  group('Registre : annulations (R5)', () {
    OperationAInscrire annuler(int seq) => OperationAInscrire(typeAnnulation, {
      cleSequenceAnnulee: seq,
      'motif': 'erreur',
    });

    test(
      "une annulation référence l'entrée annulée, l'original reste",
      () async {
        final (r, s) = await _registre();
        await _inscrire(r, 2);
        await r.inscrire([annuler(1)], _t0.add(const Duration(hours: 1)));
        expect(s.brut, hasLength(3));
        expect(s.brut[0].donnees['montant'], 1000);
        expect(r.annulees, {1});
        expect(await r.verifier(), isA<JournalIntegre>());
      },
    );

    test('refuse une double annulation', () async {
      final (r, _) = await _registre();
      await _inscrire(r, 1);
      await r.inscrire([annuler(1)], _t0);
      expect(
        () => r.inscrire([annuler(1)], _t0),
        throwsA(isA<AnnulationRefusee>()),
      );
      expect(r.derniereSequence, 2);
    });

    test(
      "refuse d'annuler une annulation, une entrée future ou absente",
      () async {
        final (r, _) = await _registre();
        await _inscrire(r, 1);
        await r.inscrire([annuler(1)], _t0);
        for (final cible in [2, 3, 99, 0]) {
          await expectLater(
            r.inscrire([annuler(cible)], _t0),
            throwsA(isA<AnnulationRefusee>()),
          );
        }
        await expectLater(
          r.inscrire([const OperationAInscrire(typeAnnulation, {})], _t0),
          throwsA(isA<AnnulationRefusee>()),
        );
        expect(const AnnulationRefusee(3, 'x').toString(), contains('#3'));
      },
    );

    test('un lot refusé ne laisse rien au journal', () async {
      final (r, s) = await _registre();
      await _inscrire(r, 1);
      await expectLater(
        r.inscrire([
          const OperationAInscrire('a', {}),
          annuler(1),
          annuler(1),
        ], _t0),
        throwsA(isA<AnnulationRefusee>()),
      );
      expect(s.brut, hasLength(1));
      expect(r.annulees, isEmpty);
    });

    test('une annulation forgée dans la base est détectée', () async {
      final (r, s) = await _registre();
      await _inscrire(r, 2);
      await r.inscrire([annuler(1)], _t0.add(const Duration(hours: 1)));
      await r.inscrire([
        const OperationAInscrire('x', {}),
      ], _t0.add(const Duration(hours: 2)));
      // Re-signée avec la bonne clé : on vérifie l'invariant, pas le MAC.
      final sig = SignataireHmacSha256(_cle);
      final e = s.brut[3];
      final d = {cleSequenceAnnulee: 1};
      final octets = EntreeJournal.octetsASigner(
        4,
        e.horodatage,
        typeAnnulation,
        d,
        e.macPrecedent,
      );
      s.brut[3] = _copie(
        e,
        type: typeAnnulation,
        donnees: d,
        mac: await sig.signer(octets),
      );
      expect(
        ((await r.verifier()) as JournalRompu).cause,
        CauseRupture.annulationInvalide,
      );
    });

    test('les annulations avant un point de contrôle sont relues', () async {
      final (r, s) = await _registre();
      await _inscrire(r, 2);
      await r.inscrire([annuler(2)], _t0.add(const Duration(hours: 1)));
      final pdc = await r.pointDeControle();
      final r2 = RegistreJournal(s, SignataireHmacSha256(_cle));
      await r2.ouvrir(depuis: pdc);
      expect(r2.annulees, {2});
    });
  });

  group('Entrée et signataire', () {
    test("toString n'expose pas les données", () async {
      final (r, s) = await _registre();
      await _inscrire(r, 1);
      expect(s.brut.first.toString(), isNot(contains('1000')));
      expect(SignataireHmacSha256(_cle).toString(), isNot(contains('0')));
    });

    test('refuse un horodatage local', () {
      expect(
        () => EntreeJournal(
          sequence: 1,
          horodatage: DateTime(2026),
          type: 'x',
          donnees: const {},
          macPrecedent: macOrigine,
          mac: macOrigine,
        ),
        throwsArgumentError,
      );
    });

    test('clé HMAC trop courte refusée', () {
      expect(() => SignataireHmacSha256([1, 2, 3]), throwsArgumentError);
    });

    test('HMAC-SHA256 conforme à une implémentation de référence', () async {
      // Référence : Python hmac.new(bytes(range(32)), b'abc', sha256).
      final mac = await SignataireHmacSha256(_cle)
          .signer(Uint8List.fromList('abc'.codeUnits));
      expect(
        hex(mac),
        'f0133729c4163dede81e21cd47839256da58171238c8a0d874397c73b14e1e47',
      );
      expect(egauxTempsConstant(mac, mac), isTrue);
      expect(egauxTempsConstant(mac, mac.sublist(1)), isFalse);
    });

    test('lecture du stockage hors bornes', () async {
      final s = StockageJournalEnMemoire();
      expect(await s.lire(1), isNull);
      expect(await s.derniere(), isNull);
      expect(await s.lireDepuis(0).toList(), isEmpty);
    });
  });
}
