import 'package:finance_domain/finance_domain.dart';
import 'package:test/test.dart';

import 'banc.dart';

final class SondeFausse implements SondeIntegrite {
  SondeFausse([this.releves = const {IndiceCompromission.binaireSu}]);
  Set<IndiceCompromission> releves;
  bool enPanne = false;

  @override
  Future<Set<IndiceCompromission>> indices() async {
    if (enPanne) throw StateError('canal natif indisponible');
    return releves;
  }
}

/// Q21 : un téléphone rooté ou jailbreaké avertit ou ferme les déblocages R4.
void main() {
  late Banc b;
  late SondeFausse sonde;

  Future<void> preparer(PolitiqueAppareilCompromis politique) async {
    sonde = SondeFausse();
    b = await Banc.creer(sonde: sonde, politique: politique);
    await b.installer();
    await b.salaire(5000000);
    b.enroler('mama');
    await b.ok(
      DesignerPersonneDeConfiance(
        id: 'mama',
        nom: 'Mama',
        code: b.code('mama'),
      ),
    );
    b.avancer(const Duration(minutes: 1));
  }

  DebloquerCoffre retrait(int m, {String id = 'x'}) =>
      DebloquerCoffre(id: id, coffre: 'mt07', montant: Gnf(m));

  Map<String, Object?> accord(List<EntreeJournal> entrees) =>
      entrees.firstWhere((e) => e.type == Ev.deblocageAccorde).donnees;

  group('politique par défaut : bloquer l’urgence', () {
    setUp(() => preparer(PolitiqueAppareilCompromis.bloquerUrgence));

    test('la politique par défaut du moteur est bloquerUrgence', () {
      expect(
        b.moteur.politiqueAppareil,
        PolitiqueAppareilCompromis.bloquerUrgence,
      );
    });

    test('urgence refusée, sans consommer le quota', () async {
      final besoin = await b.bloque(retrait(1));
      expect(besoin.urgencePossible, isFalse);
      expect(besoin.appareilCompromis, isTrue);
      await b.refus(
        retrait(1),
        CodeRefus.urgenceAppareilCompromis,
        d: const DeblocageUrgence(motif: 'x'),
      );
      expect(b.etat.trimestresUrgence, isEmpty);
    });

    test('R2 : dépassement de plafond, urgence refusée aussi', () async {
      await b.ok(b.depense(1000000));
      await b.refus(
        b.depense(1, id: 'd2'),
        CodeRefus.urgenceAppareilCompromis,
        d: const DeblocageUrgence(motif: 'x'),
      );
    });

    test('Q13 : remplacement sans l’ancienne refusé', () async {
      b.enroler('papa');
      await b.refus(
        RemplacerPersonneDeConfiance(
          id: 'papa',
          nom: 'Papa',
          codeNouvelle: b.code('papa'),
          motif: 'Mama injoignable',
        ),
        CodeRefus.urgenceAppareilCompromis,
      );
    });

    test('la personne de confiance débloque, marqué au journal', () async {
      final entrees = await b.ok(
        retrait(100000),
        d: DeblocageConfiance(motif: 'x', code: b.code('mama')),
      );
      expect(accord(entrees)['appareil_compromis'], isTrue);
      await b.verifierRejeu();
    });

    test('téléphone sain : urgence permise, aucune marque', () async {
      sonde.releves = {};
      final besoin = await b.bloque(retrait(1));
      expect(besoin.urgencePossible, isTrue);
      expect(besoin.appareilCompromis, isFalse);
      final entrees = await b.ok(
        retrait(1),
        d: const DeblocageUrgence(motif: 'x'),
      );
      expect(accord(entrees).containsKey('appareil_compromis'), isFalse);
    });

    test('sonde en panne = téléphone compromis (refus par défaut)', () async {
      sonde
        ..releves = {}
        ..enPanne = true;
      await b.refus(
        retrait(1),
        CodeRefus.urgenceAppareilCompromis,
        d: const DeblocageUrgence(motif: 'x'),
      );
    });

    test('les opérations sans déblocage restent permises', () async {
      await b.ok(b.depense(1000));
    });
  });

  group('bloquer tout', () {
    setUp(() => preparer(PolitiqueAppareilCompromis.bloquerTout));

    test('personne de confiance refusée', () async {
      await b.refus(
        retrait(100000),
        CodeRefus.appareilCompromis,
        d: DeblocageConfiance(motif: 'x', code: b.code('mama')),
      );
    });

    test('urgence refusée', () async {
      await b.refus(
        retrait(1),
        CodeRefus.appareilCompromis,
        d: const DeblocageUrgence(motif: 'x'),
      );
      expect(b.etat.trimestresUrgence, isEmpty);
    });
  });

  group('avertir', () {
    setUp(() => preparer(PolitiqueAppareilCompromis.avertir));

    test('urgence permise, avertie et marquée au journal', () async {
      final besoin = await b.bloque(retrait(1));
      expect(besoin.urgencePossible, isTrue);
      expect(besoin.appareilCompromis, isTrue);
      final entrees = await b.ok(
        retrait(1),
        d: const DeblocageUrgence(motif: 'x'),
      );
      expect(accord(entrees)['appareil_compromis'], isTrue);
      await b.verifierRejeu();
    });
  });

  test('la sonde neutre ne relève rien', () async {
    expect(await const SondeIntegriteNeutre().indices(), isEmpty);
  });
}
