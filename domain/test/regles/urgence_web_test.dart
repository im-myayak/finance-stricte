import 'package:finance_domain/finance_domain.dart';
import 'package:test/test.dart';

import 'banc.dart';

/// Version web (ADR 0012) : le navigateur ne protège pas le quota d'urgence
/// contre le retour à une ancienne copie des données. La voie d'urgence y est
/// fermée ; seule la personne de confiance débloque.
void main() {
  late Banc b;
  setUp(() async {
    b = await Banc.creer(urgenceAutorisee: false);
    await b.installer();
    await b.salaire(5000000);
  });

  DebloquerCoffre retrait(int m, {String id = 'x'}) =>
      DebloquerCoffre(id: id, coffre: 'mt07', montant: Gnf(m));

  test(
    'le déblocage d’urgence est refusé, même dans les limites Q10',
    () async {
      final besoin = await b.bloque(retrait(1));
      expect(besoin.urgencePossible, isFalse);
      await b.refus(
        retrait(1),
        CodeRefus.urgenceIndisponible,
        d: const DeblocageUrgence(motif: 'x'),
      );
      expect(b.etat.trimestresUrgence, isEmpty);
    },
  );

  test('R2 aussi : dépassement de plafond sans urgence possible', () async {
    await b.ok(b.depense(1000000));
    await b.refus(
      b.depense(1, id: 'd2'),
      CodeRefus.urgenceIndisponible,
      d: const DeblocageUrgence(motif: 'x'),
    );
  });

  test('la personne de confiance débloque toujours', () async {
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
      retrait(100000),
      d: DeblocageConfiance(motif: 'x', code: b.code('mama')),
    );
  });

  test(
    'Q13 : remplacement sans l’ancienne refusé (il consomme l’urgence)',
    () async {
      b.enroler('mama');
      b.enroler('papa');
      await b.ok(
        DesignerPersonneDeConfiance(
          id: 'mama',
          nom: 'Mama',
          code: b.code('mama'),
        ),
      );
      b.avancer(const Duration(minutes: 1));
      await b.refus(
        RemplacerPersonneDeConfiance(
          id: 'papa',
          nom: 'Papa',
          codeNouvelle: b.code('papa'),
          motif: 'Mama injoignable',
        ),
        CodeRefus.urgenceIndisponible,
      );
    },
  );

  test('un déblocage non nécessaire reste sans effet', () async {
    await b.ok(b.depense(10), d: const DeblocageUrgence(motif: 'x'));
  });
}
