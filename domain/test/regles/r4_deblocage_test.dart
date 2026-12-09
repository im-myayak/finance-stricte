import 'package:finance_domain/finance_domain.dart';
import 'package:test/test.dart';

import 'banc.dart';

void main() {
  late Banc b;
  setUp(() async {
    b = await Banc.creer();
    await b.installer();
    await b.salaire(5000000);
  });

  DebloquerCoffre retrait(int m, {String id = 'x'}) =>
      DebloquerCoffre(id: id, coffre: 'mt07', montant: Gnf(m));

  Future<void> designerMama() async {
    b.enroler('mama');
    await b.ok(
      DesignerPersonneDeConfiance(
        id: 'mama',
        nom: 'Mama',
        code: b.code('mama'),
      ),
    );
  }

  group('R4 — motif et horloge', () {
    test('motif obligatoire', () async {
      await b.refus(
        retrait(1),
        CodeRefus.motifObligatoire,
        d: const DeblocageUrgence(motif: '   '),
      );
    });

    test(
      'Q19 : écart suspect avec l’heure réseau → déblocage refusé',
      () async {
        b.reseau.t = b.sys.t.subtract(const Duration(days: 1));
        await b.refus(
          retrait(1),
          CodeRefus.horlogeNonFiable,
          d: const DeblocageUrgence(motif: 'x'),
        );
        b.reseau.t = b.sys.t;
        await b.ok(retrait(1), d: const DeblocageUrgence(motif: 'x'));
      },
    );

    test('un déblocage non nécessaire ne consomme pas le quota', () async {
      await b.ok(b.depense(10), d: const DeblocageUrgence(motif: 'x'));
      expect(b.etat.trimestresUrgence, isEmpty);
    });
  });

  group('R4 — urgence : 1 par trimestre civil, partagée (Q9)', () {
    test(
      'le second déblocage du trimestre est refusé, budget ou coffre',
      () async {
        await b.ok(retrait(100000), d: const DeblocageUrgence(motif: 'a'));
        await b.ok(b.depense(900000));
        await b.refus(
          b.depense(200000, id: 'd2'),
          CodeRefus.quotaUrgenceEpuise,
          d: const DeblocageUrgence(motif: 'b'),
        );
      },
    );

    test('quota rendu au trimestre suivant', () async {
      await b.ok(retrait(100000), d: const DeblocageUrgence(motif: 'a'));
      b.allerAu(Jour(2027, 1, 2));
      await b.ok(
        retrait(100000, id: 'y'),
        d: const DeblocageUrgence(motif: 'b'),
      );
      expect(b.etat.trimestresUrgence, {'2026-T4', '2027-T1'});
    });

    test('reculer la date du téléphone ne rend pas le quota', () async {
      b.allerAu(Jour(2027, 1, 2));
      await b.ok(retrait(100000), d: const DeblocageUrgence(motif: 'a'));
      b.allerAu(Jour(2026, 12, 30));
      await b.refus(
        retrait(100000, id: 'y'),
        CodeRefus.horlogeNonFiable,
        d: const DeblocageUrgence(motif: 'b'),
      );
    });

    test('Q17 : restaurer un journal ancien ne rend pas le quota', () async {
      final ancien = StockageJournalEnMemoire();
      await ancien.ajouter(List.of(b.journal.brut));
      await b.ok(retrait(100000), d: const DeblocageUrgence(motif: 'a'));
      await b.rouvrir(autreJournal: ancien);
      expect(b.etat.trimestresUrgence, isEmpty);
      await b.refus(
        retrait(100000, id: 'y'),
        CodeRefus.quotaUrgenceEpuise,
        d: const DeblocageUrgence(motif: 'b'),
      );
    });
  });

  group('R4 — personne de confiance (code à usage unique)', () {
    test('sans personne désignée, la voie confiance est refusée', () async {
      await b.refus(
        retrait(900000),
        CodeRefus.aucunePersonneDeConfiance,
        d: const DeblocageConfiance(motif: 'x', code: '000000'),
      );
    });

    test('déblocage sans limite de montant, tracé', () async {
      await designerMama();
      b.avancer(const Duration(minutes: 1));
      final e = await b.ok(
        retrait(1000000),
        d: DeblocageConfiance(motif: 'opération', code: b.code('mama')),
      );
      expect(e.first.donnees['voie'], 'confiance');
      expect(e.first.donnees['contact'], 'mama');
      expect(e.first.donnees['motif'], 'opération');
      expect(e.first.donnees.containsKey('code'), isFalse);
      expect(b.coffre('mt07'), Gnf.zero);
      expect(b.etat.trimestresUrgence, isEmpty);
      await b.verifierRejeu();
    });

    test('code faux refusé', () async {
      await designerMama();
      b.avancer(const Duration(minutes: 1));
      await b.refus(
        retrait(1),
        CodeRefus.codeInvalide,
        d: const DeblocageConfiance(motif: 'x', code: '000000'),
      );
    });

    test('un code ne sert qu’une fois, même après redémarrage', () async {
      await designerMama();
      b.avancer(const Duration(minutes: 1));
      final code = b.code('mama');
      await b.ok(
        retrait(1),
        d: DeblocageConfiance(motif: 'x', code: code),
      );
      await b.refus(
        retrait(1, id: 'y'),
        CodeRefus.codeInvalide,
        d: DeblocageConfiance(motif: 'x', code: code),
      );
      await b.rouvrir();
      await b.refus(
        retrait(1, id: 'y'),
        CodeRefus.codeInvalide,
        d: DeblocageConfiance(motif: 'x', code: code),
      );
    });

    test(
      'Q17 : code déjà utilisé refusé même avec un journal ancien',
      () async {
        await designerMama();
        final ancien = StockageJournalEnMemoire();
        await ancien.ajouter(List.of(b.journal.brut));
        b.avancer(const Duration(minutes: 1));
        final code = b.code('mama');
        await b.ok(
          retrait(1),
          d: DeblocageConfiance(motif: 'x', code: code),
        );
        await b.rouvrir(autreJournal: ancien);
        await b.refus(
          retrait(1, id: 'y'),
          CodeRefus.codeInvalide,
          d: DeblocageConfiance(motif: 'x', code: code),
        );
      },
    );

    test('désignation : code d’enrôlement exigé, une seule fois', () async {
      b.enroler('mama');
      await b.refus(
        const DesignerPersonneDeConfiance(
          id: 'mama',
          nom: 'Mama',
          code: '000000',
        ),
        CodeRefus.codeInvalide,
      );
      await b.refus(
        DesignerPersonneDeConfiance(id: 'mama', nom: '', code: b.code('mama')),
        CodeRefus.nomVide,
      );
      await designerMama();
      b.enroler('papa');
      await b.refus(
        DesignerPersonneDeConfiance(
          id: 'papa',
          nom: 'Papa',
          code: b.code('papa'),
        ),
        CodeRefus.personneDeConfianceDejaDesignee,
      );
    });
  });

  group('R4 — remplacement de la personne de confiance', () {
    setUp(() async {
      await designerMama();
      b.enroler('papa');
      b.avancer(const Duration(minutes: 1));
    });

    test('avec l’ancienne : effet après 7 jours', () async {
      await b.ok(
        RemplacerPersonneDeConfiance(
          id: 'papa',
          nom: 'Papa',
          codeNouvelle: b.code('papa'),
          codeAncienne: b.code('mama'),
        ),
      );
      expect(b.etat.personneActive(b.aujourdhui)!.id, 'mama');
      expect(
        b.etat.remplacementEnAttente(b.aujourdhui)!.effet,
        Jour(2026, 12, 16),
      );
      b.enroler('tata');
      b.avancer(const Duration(minutes: 1));
      await b.refus(
        RemplacerPersonneDeConfiance(
          id: 'tata',
          nom: 'Tata',
          codeNouvelle: b.code('tata'),
          codeAncienne: b.code('mama'),
        ),
        CodeRefus.remplacementEnCours,
      );
      b.allerAu(Jour(2026, 12, 16));
      expect(b.etat.personneActive(b.aujourdhui)!.id, 'papa');
      await b.ok(
        retrait(10),
        d: DeblocageConfiance(motif: 'x', code: b.code('papa')),
      );
    });

    test('avec un code de l’ancienne faux : refusé', () async {
      await b.refus(
        RemplacerPersonneDeConfiance(
          id: 'papa',
          nom: 'Papa',
          codeNouvelle: b.code('papa'),
          codeAncienne: '000000',
        ),
        CodeRefus.codeInvalide,
      );
    });

    test(
      'Q13 : sans l’ancienne, urgence consommée et effet à 30 jours',
      () async {
        await b.refus(
          RemplacerPersonneDeConfiance(
            id: 'papa',
            nom: 'Papa',
            codeNouvelle: b.code('papa'),
          ),
          CodeRefus.motifObligatoire,
        );
        final e = await b.ok(
          RemplacerPersonneDeConfiance(
            id: 'papa',
            nom: 'Papa',
            codeNouvelle: b.code('papa'),
            motif: 'Mama injoignable',
          ),
        );
        expect(e.map((x) => x.type), [
          Ev.deblocageAccorde,
          Ev.confianceDesignee,
        ]);
        expect(b.etat.trimestresUrgence, {'2026-T4'});
        expect(
          b.etat.remplacementEnAttente(b.aujourdhui)!.effet,
          Jour(2027, 1, 8),
        );
        await b.verifierRejeu();
      },
    );

    test(
      'Q13 : sans quota d’urgence, remplacement sans l’ancienne refusé',
      () async {
        await b.ok(retrait(1), d: const DeblocageUrgence(motif: 'x'));
        await b.refus(
          RemplacerPersonneDeConfiance(
            id: 'papa',
            nom: 'Papa',
            codeNouvelle: b.code('papa'),
            motif: 'm',
          ),
          CodeRefus.quotaUrgenceEpuise,
        );
      },
    );

    test('identifiant déjà utilisé, sans personne active', () async {
      await b.refus(
        RemplacerPersonneDeConfiance(
          id: 'mama',
          nom: 'M',
          codeNouvelle: b.code('mama'),
        ),
        CodeRefus.identifiantDejaUtilise,
      );
      final b2 = await Banc.creer();
      await b2.installer();
      b2.enroler('papa');
      await b2.refus(
        RemplacerPersonneDeConfiance(
          id: 'papa',
          nom: 'P',
          codeNouvelle: b2.code('papa'),
        ),
        CodeRefus.aucunePersonneDeConfiance,
      );
    });
  });
}
