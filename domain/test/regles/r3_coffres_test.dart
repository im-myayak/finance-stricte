import 'package:finance_domain/finance_domain.dart';
import 'package:test/test.dart';

import 'banc.dart';

void main() {
  late Banc b;
  setUp(() async {
    b = await Banc.creer();
    await b.installer();
    await b.salaire(5000000); // MT-07 : 1 000 000
  });

  group('R3 — coffres verrouillés', () {
    test('débloquer un coffre verrouillé exige R4', () async {
      final r = await b.bloque(
        const DebloquerCoffre(id: 'x', coffre: 'mt07', montant: Gnf(250000)),
      );
      final besoin = r.besoins.single as RetraitCoffre;
      expect(besoin.montant, const Gnf(250000));
      expect(besoin.solde, const Gnf(1000000));
      expect(r.urgencePossible, isTrue);
      expect(b.coffre('mt07'), const Gnf(1000000));
    });

    test('urgence : au plus 25 % du solde du coffre (Q10)', () async {
      await b.refus(
        const DebloquerCoffre(id: 'x', coffre: 'mt07', montant: Gnf(250001)),
        CodeRefus.urgenceInsuffisante,
        d: const DeblocageUrgence(motif: 'hôpital'),
      );
      final e = await b.ok(
        const DebloquerCoffre(id: 'x', coffre: 'mt07', montant: Gnf(250000)),
        d: const DeblocageUrgence(motif: 'hôpital'),
      );
      expect(e.map((x) => x.type), [Ev.deblocageAccorde, Ev.deblocageCoffre]);
      expect(b.coffre('mt07'), const Gnf(750000));
      expect(b.disponible, const Gnf(2250000));
      await b.verifierRejeu();
    });

    test(
      'dépense liée à un coffre verrouillé : R4 sur la part du coffre',
      () async {
        final r = await b.bloque(
          b.depense(100000, lien: const LienCoffre('mt07')),
        );
        expect(r.besoins.single, isA<RetraitCoffre>());
      },
    );

    test('montant au-delà du solde, coffre inconnu', () async {
      await b.refus(
        const DebloquerCoffre(id: 'x', coffre: 'mt07', montant: Gnf(1000001)),
        CodeRefus.montantInvalide,
      );
      await b.refus(
        const DebloquerCoffre(id: 'x', coffre: 'zz', montant: Gnf(1)),
        CodeRefus.coffreInconnu,
      );
    });

    test('verser en plus dans un coffre, depuis le disponible', () async {
      await b.ok(
        const VerserDansCoffre(id: 'v', coffre: 'mt07', montant: Gnf(500000)),
      );
      expect(b.coffre('mt07'), const Gnf(1500000));
      expect(b.disponible, const Gnf(1500000));
      await b.refus(
        const VerserDansCoffre(id: 'v2', coffre: 'mt07', montant: Gnf(1500001)),
        CodeRefus.disponibleInsuffisant,
      );
      await b.refus(
        const VerserDansCoffre(id: 'v3', coffre: 'mt07', montant: Gnf.zero),
        CodeRefus.montantInvalide,
      );
    });
  });

  group('R3 — Q7 modification d’un coffre', () {
    ModifierCoffre m({
      int objectif = 70000000,
      Jour? echeance,
      int versement = 1000000,
    }) => ModifierCoffre(
      id: 'mt07',
      objectif: Gnf(objectif),
      echeance: echeance ?? Jour(2032, 12, 31),
      versementMensuel: Gnf(versement),
    );

    test('plus strict : libre', () async {
      await b.ok(
        m(objectif: 75000000, echeance: Jour(2033, 6, 30), versement: 1200000),
      );
      final k = b.etat.coffres['mt07']!;
      expect(k.objectif, const Gnf(75000000));
      expect(k.echeance, Jour(2033, 6, 30));
      expect(k.versementMensuel, const Gnf(1200000));
    });

    test('moins strict : personne de confiance seulement', () async {
      for (final c in [
        m(objectif: 1000000),
        m(echeance: Jour(2027, 1, 1)),
        m(versement: 500000),
      ]) {
        final r = await b.bloque(c);
        expect(r.besoins.single, isA<AssouplissementCoffre>());
        expect(r.urgencePossible, isFalse);
      }
    });

    test('valeurs invalides', () async {
      await b.refus(m(objectif: 0), CodeRefus.montantInvalide);
      await b.refus(m(echeance: b.aujourdhui), CodeRefus.echeanceInvalide);
    });
  });

  group('R3 — Q11 coffre à terme', () {
    setUp(() async {
      await b.ok(
        CreerCoffre(
          id: 'tabaski',
          nom: 'Tabaski',
          objectif: const Gnf(2000000),
          echeance: Jour(2026, 12, 20),
          versementMensuel: const Gnf(500000),
        ),
      );
      await b.ok(
        const VerserDansCoffre(
          id: 'v',
          coffre: 'tabaski',
          montant: Gnf(800000),
        ),
      );
    });

    test('échéance passée sans objectif : prolonger ou libérer', () async {
      await b.refus(
        const LibererCoffre('tabaski'),
        CodeRefus.echeanceNonAtteinte,
      );
      b.allerAu(Jour(2026, 12, 21));
      expect(
        b.etat.coffres['tabaski']!.echeanceDepassee(
          b.aujourdhui,
          horlogeFiable: true,
        ),
        isTrue,
      );
      // Toujours verrouillé tant que l'utilisateur n'a pas choisi.
      await b.bloque(
        const DebloquerCoffre(id: 'x', coffre: 'tabaski', montant: Gnf(1)),
      );
      await b.refus(
        ProlongerCoffre('tabaski', b.aujourdhui),
        CodeRefus.echeanceInvalide,
      );
      await b.ok(ProlongerCoffre('tabaski', Jour(2027, 3, 1)));
      expect(b.etat.coffres['tabaski']!.echeance, Jour(2027, 3, 1));
    });

    test('libéré : l’argent ne sort que par une dépense liée', () async {
      b.allerAu(Jour(2026, 12, 21));
      await b.ok(const LibererCoffre('tabaski'));
      expect(b.etat.coffres['tabaski']!.aTerme, isTrue);
      await b.refus(
        const DebloquerCoffre(id: 'x', coffre: 'tabaski', montant: Gnf(1)),
        CodeRefus.coffreATerme,
      );
      await b.refus(const LibererCoffre('tabaski'), CodeRefus.coffreATerme);
      await b.refus(
        const VerserDansCoffre(id: 'v2', coffre: 'tabaski', montant: Gnf(1)),
        CodeRefus.coffreATerme,
      );
      // Mouton à 900 000 : 800 000 du coffre, 100 000 du disponible, sans R4.
      final e = (await b.ok(
        b.depense(900000, lien: const LienCoffre('tabaski')),
      )).single;
      expect(e.donnees['part_reserve'], 800000);
      expect(e.donnees['part_disponible'], 100000);
      expect(e.donnees['depassement'], isFalse);
      expect(b.coffre('tabaski'), Gnf.zero);
      await b.verifierRejeu();
    });

    test('objectif atteint : à terme sans attendre l’échéance', () async {
      await b.ok(
        const VerserDansCoffre(
          id: 'v2',
          coffre: 'tabaski',
          montant: Gnf(1200000),
        ),
      );
      expect(b.etat.coffres['tabaski']!.aTerme, isTrue);
      await b.refus(
        ProlongerCoffre('tabaski', Jour(2030, 1, 1)),
        CodeRefus.coffreATerme,
      );
    });

    test('Q19 : horloge suspecte → échéance ignorée, choix bloqué', () async {
      b.allerAu(Jour(2026, 12, 21));
      b.reseau.t = DateTime.utc(2026, 12, 10);
      await b.refus(const LibererCoffre('tabaski'), CodeRefus.horlogeNonFiable);
      expect(
        b.etat.coffres['tabaski']!.echeanceDepassee(
          b.aujourdhui,
          horlogeFiable: false,
        ),
        isFalse,
      );
    });

    test('dépense liée : catégorie interdite, coffre inconnu', () async {
      await b.refus(
        SaisirDepense(
          id: 'd',
          compte: 'banque',
          montant: const Gnf(1),
          jour: b.aujourdhui,
          categorie: 'alim',
          lien: const LienCoffre('tabaski'),
        ),
        CodeRefus.categorieInterdite,
      );
      await b.refus(
        b.depense(1, lien: const LienCoffre('zz')),
        CodeRefus.coffreInconnu,
      );
    });
  });

  group('Coffres — création et coffre de fin de période', () {
    test('contrôles de création', () async {
      CreerCoffre c({
        String id = 'n',
        String nom = 'N',
        int objectif = 1,
        Jour? echeance,
      }) => CreerCoffre(
        id: id,
        nom: nom,
        objectif: Gnf(objectif),
        echeance: echeance ?? Jour(2030, 1, 1),
        versementMensuel: const Gnf(1),
      );
      await b.refus(c(id: 'mt07'), CodeRefus.identifiantDejaUtilise);
      await b.refus(c(nom: ' '), CodeRefus.nomVide);
      await b.refus(c(objectif: 0), CodeRefus.montantInvalide);
      await b.refus(c(echeance: b.aujourdhui), CodeRefus.echeanceInvalide);
    });

    test('coffre de fin de période : inconnu ou à terme refusé', () async {
      await b.refus(
        const ChoisirCoffreFinDePeriode('zz'),
        CodeRefus.coffreInconnu,
      );
      await b.ok(
        CreerCoffre(
          id: 'p',
          nom: 'P',
          objectif: const Gnf(1),
          echeance: Jour(2030, 1, 1),
          versementMensuel: const Gnf(1),
        ),
      );
      await b.ok(const VerserDansCoffre(id: 'v', coffre: 'p', montant: Gnf(1)));
      await b.refus(
        const ChoisirCoffreFinDePeriode('p'),
        CodeRefus.coffreATerme,
      );
    });
  });
}
