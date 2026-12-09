import 'package:finance_domain/finance_domain.dart';
import 'package:test/test.dart';

import 'banc.dart';

void main() {
  late Banc b;
  setUp(() async {
    b = await Banc.creer();
    await b.installer();
  });

  group('Annulation (R5, Q8)', () {
    test(
      'dépense annulée librement dans les 24 h, l’original reste au journal',
      () async {
        await b.salaire(5000000);
        final d = (await b.ok(b.depense(300000))).single;
        b.avancer(const Duration(hours: 23));
        await b.ok(Annuler(d.sequence, 'erreur de saisie'));
        expect(b.disponible, const Gnf(2000000));
        expect(
          b.etat.depenseCategorie('alim', b.etat.periodeOuverte!),
          Gnf.zero,
        );
        expect(
          b.journal.brut.where((e) => e.sequence == d.sequence),
          hasLength(1),
        );
        await b.refus(Annuler(d.sequence, 'x'), CodeRefus.operationDejaAnnulee);
        await b.verifierRejeu();
      },
    );

    test('après 24 h : R4', () async {
      await b.salaire(5000000);
      final d = (await b.ok(b.depense(300000))).single;
      b.avancer(const Duration(hours: 25));
      final r = await b.bloque(Annuler(d.sequence, 'x'));
      expect(r.besoins.single, isA<AnnulationProtegee>());
      await b.ok(
        Annuler(d.sequence, 'x'),
        d: const DeblocageUrgence(motif: 'oubli'),
      );
    });

    test('paiement d’engagement annulé : réserve rétablie', () async {
      await b.salaire(5000000);
      final p = (await b.ok(
        b.depense(450000, lien: const LienEngagement('maison')),
      )).single;
      expect(b.etat.engagements['maison']!.reserve, Gnf.zero);
      await b.ok(Annuler(p.sequence, 'x'));
      expect(b.etat.engagements['maison']!.reserve, const Gnf(500000));
      expect(b.etat.restesFinPeriode, isEmpty);
    });

    test(
      'transfert annulé ; refusé si la destination a déjà dépensé',
      () async {
        await b.salaire(5000000);
        final t = (await b.ok(
          Transferer(
            id: 't',
            source: 'banque',
            destination: 'om',
            montant: const Gnf(100000),
            jour: b.aujourdhui,
            frais: const Gnf(1000),
          ),
        )).single;
        await b.ok(b.depense(50000, compte: 'om', id: 'd'));
        await b.refus(Annuler(t.sequence, 'x'), CodeRefus.soldeInsuffisant);
        final t2 = (await b.ok(
          Transferer(
            id: 't2',
            source: 'banque',
            destination: 'cash',
            montant: const Gnf(100000),
            jour: b.aujourdhui,
            frais: const Gnf(1000),
          ),
        )).single;
        await b.ok(Annuler(t2.sequence, 'x'));
        expect(b.solde('cash'), const Gnf(100000));
        expect(
          b.etat.depenseCategorie('frais', b.etat.periodeOuverte!),
          const Gnf(1000),
        );
      },
    );

    test('revenu : R4 et retraits de coffre limités (Q8, Q10)', () async {
      final s = (await b.salaire(5000000)).single;
      final r = await b.bloque(Annuler(s.sequence, 'doublon'));
      expect(r.besoins.whereType<AnnulationProtegee>(), hasLength(1));
      final retrait = r.besoins.whereType<RetraitCoffre>().single;
      expect(retrait.montant, const Gnf(1000000));
      // 100 % du coffre : au-delà de l'urgence.
      expect(r.urgencePossible, isFalse);
      b.enroler('mama');
      await b.ok(
        DesignerPersonneDeConfiance(
          id: 'mama',
          nom: 'Mama',
          code: b.code('mama'),
        ),
      );
      b.avancer(const Duration(minutes: 1));
      await b.ok(
        Annuler(s.sequence, 'doublon'),
        d: DeblocageConfiance(motif: 'saisi deux fois', code: b.code('mama')),
      );
      expect(b.solde('banque'), Gnf.zero);
      expect(b.coffre('mt07'), Gnf.zero);
      expect(b.disponible, Gnf.zero);
      expect(b.etat.obligationsReclamees, isEmpty);
      await b.verifierRejeu();
    });

    test('revenu : seul le dernier s’annule', () async {
      final s1 = (await b.salaire(5000000)).single;
      await b.salaire(100000, id: 's2');
      await b.refus(Annuler(s1.sequence, 'x'), CodeRefus.annulationImpossible);
    });

    test('revenu : réserve d’engagement déjà payée → impossible', () async {
      final s = (await b.salaire(5000000)).single;
      await b.ok(b.depense(500000, lien: const LienEngagement('maison')));
      await b.refus(Annuler(s.sequence, 'x'), CodeRefus.annulationImpossible);
    });

    test('revenu : disponible déjà dépensé → personne de confiance', () async {
      final s = (await b.salaire(3500000)).single; // disponible 500 000
      await b.ok(b.depense(400000));
      final r = await b.bloque(Annuler(s.sequence, 'x'));
      expect(
        r.besoins.whereType<DisponibleInsuffisant>().single.manque,
        const Gnf(400000),
      );
    });

    test('versement de coffre : R4 + retrait', () async {
      await b.salaire(5000000);
      final v = (await b.ok(
        const VerserDansCoffre(id: 'v', coffre: 'mt07', montant: Gnf(100000)),
      )).single;
      final r = await b.bloque(Annuler(v.sequence, 'x'));
      expect(r.besoins, hasLength(2));
      await b.ok(
        Annuler(v.sequence, 'x'),
        d: const DeblocageUrgence(motif: 'x'),
      );
      expect(b.coffre('mt07'), const Gnf(1000000));
      expect(b.disponible, const Gnf(2000000));
    });

    test('versement de coffre déjà dépensé → impossible', () async {
      await b.salaire(5000000);
      final v = (await b.ok(
        const VerserDansCoffre(id: 'v', coffre: 'mt07', montant: Gnf(100000)),
      )).single;
      b.enroler('mama');
      await b.ok(
        DesignerPersonneDeConfiance(
          id: 'mama',
          nom: 'Mama',
          code: b.code('mama'),
        ),
      );
      b.avancer(const Duration(minutes: 1));
      await b.ok(
        const DebloquerCoffre(id: 'x', coffre: 'mt07', montant: Gnf(1050000)),
        d: DeblocageConfiance(motif: 'x', code: b.code('mama')),
      );
      await b.refus(Annuler(v.sequence, 'x'), CodeRefus.annulationImpossible);
    });

    test('non annulables, inconnues, motif vide, période clôturée', () async {
      final s = (await b.salaire(5000000)).single;
      final d = (await b.ok(b.depense(10))).single;
      await b.refus(const Annuler(1, 'x'), CodeRefus.operationNonAnnulable);
      await b.refus(const Annuler(999, 'x'), CodeRefus.operationInconnue);
      await b.refus(Annuler(d.sequence, ' '), CodeRefus.motifObligatoire);
      final a = (await b.ok(Annuler(d.sequence, 'x'))).single;
      await b.refus(Annuler(a.sequence, 'x'), CodeRefus.operationNonAnnulable);
      b.allerAu(Jour(2026, 12, 25));
      await b.refus(Annuler(s.sequence, 'x'), CodeRefus.periodeCloturee);
    });
  });

  group('Clôture de période (Q2, Q4, Q14)', () {
    test(
      'disponible restant et reste d’engagement versés au coffre de fin',
      () async {
        await b.salaire(5000000);
        await b.ok(b.depense(400000));
        await b.ok(
          b.depense(450000, id: 'loyer', lien: const LienEngagement('maison')),
        );
        expect(b.etat.restesFinPeriode.values.single, const Gnf(50000));
        b.allerAu(Jour(2026, 12, 25));
        await b.ok(const RenommerCompte('cash', 'Poche'));
        // 1 000 000 (R1) + 1 600 000 (disponible) + 50 000 (reste maison)
        expect(b.coffre('mt07'), const Gnf(2650000));
        expect(b.etat.periodeOuverte!.debut, Jour(2026, 12, 25));
        expect(b.disponible, Gnf.zero);
        final cloture = b.journal.brut.lastWhere(
          (e) => e.type == Ev.periodeCloturee,
        );
        expect(cloture.donnees['montant_verse'], 1650000);
        await b.verifierRejeu();
      },
    );

    test(
      'Q14 : engagement payé plus cher → excédent sur le disponible',
      () async {
        await b.salaire(5000000);
        final e = (await b.ok(
          b.depense(600000, lien: const LienEngagement('maison')),
        )).single;
        expect(e.donnees['part_reserve'], 500000);
        expect(e.donnees['part_disponible'], 100000);
        expect(b.disponible, const Gnf(1900000));
        await b.refus(
          b.depense(1, id: 'z', lien: const LienEngagement('zz')),
          CodeRefus.engagementInconnu,
        );
      },
    );

    test('engagement non payé : la réserve reste due', () async {
      await b.salaire(5000000);
      b.allerAu(Jour(2026, 12, 26));
      await b.salaire(5000000, id: 's2');
      expect(b.etat.engagements['maison']!.reserve, const Gnf(1000000));
    });

    test('période sans salaire : obligations reportées en dus', () async {
      // Engagements et coffre créés le 9/12, après le début de la période :
      // rien n'est dû pour celle-ci.
      b.allerAu(Jour(2026, 12, 25));
      await b.ok(const RenommerCompte('cash', 'x'));
      expect(b.etat.totalArrieres, Gnf.zero);
      // Période du 25/12 sans salaire : tout devient dû.
      b.allerAu(Jour(2027, 1, 25));
      await b.ok(const RenommerCompte('cash', 'y'));
      expect(b.etat.arrieresEngagements['maison'], const Gnf(500000));
      expect(b.etat.arrieresEngagements['terrain'], const Gnf(1500000));
      expect(b.etat.arrieresCoffres['mt07'], const Gnf(1000000));
      await b.salaire(6000000, id: 's2');
      expect(b.etat.engagements['maison']!.reserve, const Gnf(1000000));
      expect(b.coffre('mt07'), const Gnf(2000000));
      expect(b.disponible, Gnf.zero);
    });

    test('plusieurs périodes rattrapées au redémarrage', () async {
      await b.salaire(5000000);
      b.allerAu(Jour(2027, 3, 1));
      await b.rouvrir();
      expect(b.etat.periodeOuverte!.debut, Jour(2027, 2, 25));
      expect(b.etat.periodesCloturees, hasLength(3));
      expect(b.coffre('mt07'), const Gnf(3000000));
    });

    test('découvert du disponible reporté sur la période suivante', () async {
      await b.salaire(
        4000000,
      ); // disponible 0... 1 000 000 dû au coffre ? non : 4 000 000 − 3 000 000
      b.enroler('mama');
      await b.ok(
        DesignerPersonneDeConfiance(
          id: 'mama',
          nom: 'Mama',
          code: b.code('mama'),
        ),
      );
      b.avancer(const Duration(minutes: 1));
      await b.ok(
        b.depense(1200000),
        d: DeblocageConfiance(motif: 'x', code: b.code('mama')),
      );
      expect(b.disponible, const Gnf(-200000));
      b.allerAu(Jour(2026, 12, 25));
      await b.salaire(5000000, id: 's2');
      expect(b.disponible, const Gnf(1800000));
    });

    test('sans coffre de fin de période, le disponible est reporté', () async {
      final b2 = await Banc.creer();
      await b2.ok(const Configurer(jourDePaie: 25, minimumEpargnePct: 20));
      b2.allerAu(Jour(2026, 12, 26));
      await b2.ok(
        const OuvrirCompte(
          id: 'c',
          nom: 'C',
          type: TypeCompte.banque,
          soldeInitial: Gnf.zero,
        ),
      );
      expect(b2.etat.periodesCloturees, {'2026-11-25'});
    });
  });

  group('Jour de paie modifiable sans approbation (point 8)', () {
    test('effet à la fin de la période en cours, puis transition', () async {
      await b.salaire(5000000);
      await b.ok(const ModifierJourDePaie(10));
      // La période en cours n'est pas raccourcie : plafond toujours consommé.
      await b.ok(b.depense(900000));
      await b.bloque(b.depense(200000, id: 'd2'));
      expect(b.etat.periodeOuverte!.fin, Jour(2026, 12, 25));
      b.allerAu(Jour(2026, 12, 25));
      await b.ok(const RenommerCompte('cash', 'x'));
      expect(b.etat.jourDePaie, 10);
      expect(b.etat.periodeOuverte!.debut, Jour(2026, 12, 25));
      expect(b.etat.periodeOuverte!.fin, Jour(2027, 1, 10));
      b.allerAu(Jour(2027, 1, 10));
      await b.ok(const RenommerCompte('cash', 'y'));
      expect(b.etat.periodeOuverte!.fin, Jour(2027, 2, 10));
      await b.verifierRejeu();
    });

    test(
      'revenir au jour actuel annule le changement ; jour invalide',
      () async {
        await b.ok(const ModifierJourDePaie(10));
        await b.ok(const ModifierJourDePaie(25));
        expect(b.etat.jourDePaieAVenir, isNull);
        await b.refus(const ModifierJourDePaie(32), CodeRefus.jourInvalide);
      },
    );
  });

  group('Configuration et comptes', () {
    test('configuration unique, valeurs bornées', () async {
      await b.refus(
        const Configurer(jourDePaie: 1, minimumEpargnePct: 20),
        CodeRefus.configurationDejaFaite,
      );
      final b2 = await Banc.creer();
      await b2.refus(
        const RenommerCompte('x', 'y'),
        CodeRefus.configurationAbsente,
      );
      await b2.refus(
        const Configurer(jourDePaie: 0, minimumEpargnePct: 20),
        CodeRefus.jourInvalide,
      );
      await b2.refus(
        const Configurer(jourDePaie: 25, minimumEpargnePct: 0),
        CodeRefus.pourcentageInvalide,
      );
    });

    test('comptes', () async {
      await b.refus(
        const OuvrirCompte(
          id: 'cash',
          nom: 'X',
          type: TypeCompte.especes,
          soldeInitial: Gnf.zero,
        ),
        CodeRefus.identifiantDejaUtilise,
      );
      await b.refus(
        const OuvrirCompte(
          id: 'n',
          nom: ' ',
          type: TypeCompte.especes,
          soldeInitial: Gnf.zero,
        ),
        CodeRefus.nomVide,
      );
      await b.refus(
        const OuvrirCompte(
          id: 'n',
          nom: 'N',
          type: TypeCompte.mobileMoney,
          soldeInitial: Gnf(-1),
        ),
        CodeRefus.soldeInsuffisant,
      );
      await b.ok(
        const OuvrirCompte(
          id: 'n',
          nom: 'N',
          type: TypeCompte.banque,
          soldeInitial: Gnf(-1),
        ),
      );
      await b.ok(const RenommerCompte('n', 'Ecobank'));
      expect(b.etat.comptes['n']!.nom, 'Ecobank');
      await b.ok(const ArchiverCompte('n'));
      await b.ok(const RenommerCompte('n', 'Ecobank (fermé)'));
      await b.refus(const ArchiverCompte('n'), CodeRefus.compteArchive);
      await b.refus(const RenommerCompte('zz', 'x'), CodeRefus.compteInconnu);
    });

    test('catégories et engagements', () async {
      await b.refus(
        const CreerCategorie(id: 'alim', nom: 'A', plafond: Gnf.zero),
        CodeRefus.identifiantDejaUtilise,
      );
      await b.refus(
        const CreerCategorie(id: 'n', nom: 'N', plafond: Gnf(-1)),
        CodeRefus.montantInvalide,
      );
      await b.refus(
        const CreerCategorie(id: 'n', nom: 'N', plafond: Gnf.zero, frais: true),
        CodeRefus.categorieFraisExistante,
      );
      await b.refus(const ArchiverCategorie('zz'), CodeRefus.categorieInconnue);
      CreerEngagement g({
        String id = 'n',
        int montant = 1,
        int jour = 1,
        String compte = 'banque',
      }) => CreerEngagement(
        id: id,
        nom: 'N',
        montant: Gnf(montant),
        jourDuMois: jour,
        compte: compte,
      );
      await b.refus(g(id: 'maison'), CodeRefus.identifiantDejaUtilise);
      await b.refus(g(montant: 0), CodeRefus.montantInvalide);
      await b.refus(g(jour: 32), CodeRefus.jourInvalide);
      await b.refus(g(compte: 'zz'), CodeRefus.compteInconnu);
    });

    test('dépassement de capacité int64 → refus, pas de plantage', () async {
      await b.ok(
        const OuvrirCompte(
          id: 'big',
          nom: 'B',
          type: TypeCompte.banque,
          soldeInitial: Gnf(0x7FFFFFFFFFFFFFFF),
        ),
      );
      await b.refus(
        SaisirRevenu(
          id: 'r',
          compte: 'big',
          montant: const Gnf(0x7FFFFFFFFFFFFFFF),
          jour: b.aujourdhui,
          nature: NatureRevenu.salaire,
        ),
        CodeRefus.montantInvalide,
      );
    });
  });

  group('Intégrité', () {
    test('un journal altéré empêche l’ouverture du moteur', () async {
      await b.salaire(5000000);
      final e = b.journal.brut.last;
      b.journal.brut[b.journal.brut.length - 1] = EntreeJournal(
        sequence: e.sequence,
        horodatage: e.horodatage,
        type: e.type,
        donnees: {...e.donnees, 'disponible': 4999999},
        macPrecedent: e.macPrecedent,
        mac: e.mac,
      );
      await expectLater(b.rouvrir(), throwsA(isA<JournalCorrompu>()));
    });

    test('libellés des refus sans montant', () {
      for (final c in CodeRefus.values) {
        expect(c.libelle, isNotEmpty);
        expect(c.libelle, isNot(matches(RegExp(r'\d{4}'))));
      }
      expect(const Refus(CodeRefus.nomVide).toString(), 'Refus(nomVide)');
      expect(const Refus(CodeRefus.nomVide), const Refus(CodeRefus.nomVide));
      expect(
        const Refus(CodeRefus.nomVide).hashCode,
        CodeRefus.nomVide.hashCode,
      );
    });
  });

  group('Projection et décideur', () {
    test('type d’événement inconnu : erreur franche', () {
      expect(
        () => EtatFinances().appliquer(
          EntreeJournal(
            sequence: 1,
            horodatage: DateTime.utc(2026),
            type: 'inconnu',
            donnees: const {},
            macPrecedent: macOrigine,
            mac: macOrigine,
          ),
        ),
        throwsStateError,
      );
    });

    test('décision lisible et besoins sérialisables', () {
      final d = Decideur(EtatFinances()).decider(
        const RenommerCompte('x', 'y'),
        Contexte(instant: DateTime.utc(2026), horlogeFiable: true),
      );
      expect(d.toString(), 'Refusee(configurationAbsente)');
      const besoins = <Besoin>[
        DisponibleInsuffisant(Gnf(1)),
        AssouplissementCoffre('c'),
        AnnulationProtegee(3),
        RemplacementSansAncienne(),
      ];
      for (final x in besoins) {
        expect(jsonCanonique(x.versDonnees()), contains('"type"'));
      }
      expect(const RemplacementSansAncienne().urgencePossible, isTrue);
    });
  });
}
