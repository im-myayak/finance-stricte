import 'package:finance_domain/finance_domain.dart';
import 'package:test/test.dart';

/// Banc d'essai : moteur complet sur un journal en mémoire, horloges et
/// codes de confiance maîtrisés.
final class SystemeFaux implements HeureSysteme {
  SystemeFaux(this.t);
  DateTime t;
  @override
  DateTime maintenant() => t;
}

final class ReseauFaux implements HeureReseau {
  DateTime? t;
  @override
  Future<DateTime?> heureReseau() async => t;
}

const _cleJournal = [
  1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, //
  17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 30, 31, 32,
];

String _secretHex(String contact) =>
    contact.codeUnits.map((c) => c.toRadixString(16).padLeft(2, '0')).join() *
    4;

final class Banc {
  Banc._(
    this.sys,
    this.reseau,
    this.stockage,
    this.journal, {
    this.urgenceAutorisee = true,
    this.sonde = const SondeIntegriteNeutre(),
    this.politique = PolitiqueAppareilCompromis.bloquerUrgence,
  });

  final SystemeFaux sys;
  final ReseauFaux reseau;
  final StockageSecuriseEnMemoire stockage;
  final StockageJournalEnMemoire journal;

  /// Faux sur le web (ADR 0012) : seule la personne de confiance débloque.
  final bool urgenceAutorisee;
  final SondeIntegrite sonde;
  final PolitiqueAppareilCompromis politique;
  late MoteurRegles moteur;

  /// 9 décembre 2026, 10 h. Jour de paie : le 25.
  static final DateTime debut = DateTime.utc(2026, 12, 9, 10);

  static Future<Banc> creer({
    DateTime? le,
    bool urgenceAutorisee = true,
    SondeIntegrite sonde = const SondeIntegriteNeutre(),
    PolitiqueAppareilCompromis politique =
        PolitiqueAppareilCompromis.bloquerUrgence,
  }) async {
    final b = Banc._(
      SystemeFaux(le ?? debut),
      ReseauFaux(),
      StockageSecuriseEnMemoire(),
      StockageJournalEnMemoire(),
      urgenceAutorisee: urgenceAutorisee,
      sonde: sonde,
      politique: politique,
    );
    await b.rouvrir();
    return b;
  }

  /// Nouveau moteur sur le même journal et le même stockage sécurisé
  /// (redémarrage de l'app). Avec [autreJournal] : restauration d'une
  /// sauvegarde, qui remplace aussi le point de contrôle.
  Future<void> rouvrir({StockageJournalEnMemoire? autreJournal}) async {
    if (autreJournal != null) {
      stockage.valeurs.remove(MoteurRegles.clePointDeControle);
    }
    moteur = MoteurRegles(
      registre: RegistreJournal(
        autreJournal ?? journal,
        SignataireHmacSha256(_cleJournal),
      ),
      horloge: HorlogeDeConfiance(
        systeme: sys,
        reseau: reseau,
        stockage: stockage,
        ecartTolere: const Duration(minutes: 10),
        toleranceRecul: const Duration(seconds: 5),
      ),
      verificateur: VerificateurTotp(stockage),
      stockage: stockage,
      urgenceAutorisee: urgenceAutorisee,
      sondeIntegrite: sonde,
      politiqueAppareil: politique,
    );
    await moteur.ouvrir();
  }

  EtatFinances get etat => moteur.etat;
  Jour get aujourdhui => Jour.depuisInstant(sys.t);

  void avancer(Duration d) => sys.t = sys.t.add(d);
  void allerAu(Jour j, {int heure = 10}) =>
      sys.t = DateTime.utc(j.annee, j.mois, j.jour, heure);

  /// Enrôle le TOTP d'un proche (QR code scanné sur son téléphone).
  void enroler(String contact) =>
      stockage.valeurs[VerificateurTotp.cleSecret(contact)] = _secretHex(
        contact,
      );

  /// Code affiché à cet instant par l'application du proche.
  String code(String contact, {int decalage = 0}) {
    final hexa = _secretHex(contact);
    final secret = [
      for (var i = 0; i < hexa.length; i += 2)
        int.parse(hexa.substring(i, i + 2), radix: 16),
    ];
    return VerificateurTotp.code(
      secret,
      VerificateurTotp.pasA(sys.t) + decalage,
    );
  }

  Future<Resultat> x(Commande c, {Deblocage? d}) =>
      moteur.executer(c, deblocage: d);

  /// Exécute et exige l'acceptation.
  Future<List<EntreeJournal>> ok(Commande c, {Deblocage? d}) async {
    final r = await x(c, d: d);
    expect(r, isA<Execute>(), reason: 'commande refusée : $r');
    return (r as Execute).entrees;
  }

  /// Exige un refus avec ce code.
  Future<void> refus(Commande c, CodeRefus code, {Deblocage? d}) async {
    final r = await x(c, d: d);
    expect(r, isA<Refuse>(), reason: 'attendu ${code.name}, obtenu $r');
    expect((r as Refuse).refus.code, code);
  }

  /// Exige une demande de déblocage et la renvoie.
  Future<DeblocageNecessaire> bloque(Commande c) async {
    final r = await x(c);
    expect(r, isA<DeblocageNecessaire>(), reason: 'obtenu $r');
    return r as DeblocageNecessaire;
  }

  /// Installation type du CDC : salaire le 25, comptes, catégories,
  /// engagements maison et terrain, coffre MT-07.
  Future<void> installer({int minimum = 20}) async {
    await ok(Configurer(jourDePaie: 25, minimumEpargnePct: minimum));
    await ok(
      const OuvrirCompte(
        id: 'banque',
        nom: 'Banque',
        type: TypeCompte.banque,
        soldeInitial: Gnf.zero,
      ),
    );
    await ok(
      const OuvrirCompte(
        id: 'cash',
        nom: 'Espèces',
        type: TypeCompte.especes,
        soldeInitial: Gnf(100000),
      ),
    );
    await ok(
      const OuvrirCompte(
        id: 'om',
        nom: 'Orange Money',
        type: TypeCompte.mobileMoney,
        soldeInitial: Gnf.zero,
        operateur: 'Orange',
      ),
    );
    await ok(
      const CreerCategorie(
        id: 'alim',
        nom: 'Alimentation',
        plafond: Gnf(1000000),
      ),
    );
    await ok(
      const CreerCategorie(
        id: 'transport',
        nom: 'Transport',
        plafond: Gnf(400000),
      ),
    );
    await ok(
      const CreerCategorie(
        id: 'frais',
        nom: 'Frais',
        plafond: Gnf(50000),
        frais: true,
      ),
    );
    await ok(
      const CreerEngagement(
        id: 'maison',
        nom: 'Maison',
        montant: Gnf(500000),
        jourDuMois: 5,
        compte: 'banque',
      ),
    );
    await ok(
      const CreerEngagement(
        id: 'terrain',
        nom: 'Terrain',
        montant: Gnf(1500000),
        jourDuMois: 10,
        compte: 'banque',
      ),
    );
    await ok(
      CreerCoffre(
        id: 'mt07',
        nom: 'Moto MT-07',
        objectif: const Gnf(70000000),
        echeance: Jour(2032, 12, 31),
        versementMensuel: const Gnf(1000000),
      ),
    );
    await ok(const ChoisirCoffreFinDePeriode('mt07'));
  }

  Future<List<EntreeJournal>> salaire(
    int montant, {
    String id = 's1',
    Jour? jour,
  }) => ok(
    SaisirRevenu(
      id: id,
      compte: 'banque',
      montant: Gnf(montant),
      jour: jour ?? aujourdhui,
      nature: NatureRevenu.salaire,
    ),
  );

  SaisirDepense depense(
    int montant, {
    String id = 'd1',
    String compte = 'banque',
    String? categorie = 'alim',
    LienDepense? lien,
    Jour? jour,
  }) => SaisirDepense(
    id: id,
    compte: compte,
    montant: Gnf(montant),
    jour: jour ?? aujourdhui,
    categorie: lien == null ? categorie : null,
    lien: lien,
  );

  Gnf get disponible => etat.disponible(etat.periodeOuverte!);
  Gnf solde(String compte) => etat.comptes[compte]!.solde;
  Gnf coffre(String id) => etat.coffres[id]!.solde;

  /// Le journal reste intègre et la projection rejouée est identique.
  Future<void> verifierRejeu() async {
    final avant = _empreinte(etat);
    await rouvrir();
    expect(_empreinte(etat), avant);
    expect(
      await RegistreJournal(
        journal,
        SignataireHmacSha256(_cleJournal),
      ).verifier(),
      isA<JournalIntegre>(),
    );
  }

  static String _empreinte(EtatFinances e) => [
    for (final c in e.comptes.values) '${c.id}=${c.solde.valeur}',
    for (final c in e.coffres.values) '${c.id}=${c.solde.valeur}',
    for (final g in e.engagements.values) '${g.id}=${g.reserve.valeur}',
    for (final MapEntry(:key, :value) in e.disponibles.entries)
      '$key=${value.valeur}',
    for (final MapEntry(:key, :value) in e.depensesCategorie.entries)
      '$key=${value.valeur}',
    for (final MapEntry(:key, :value) in e.arrieresEngagements.entries)
      'ae$key=${value.valeur}',
    for (final MapEntry(:key, :value) in e.arrieresCoffres.entries)
      'ac$key=${value.valeur}',
    e.trimestresUrgence.join(','),
    e.annulees.join(','),
  ].join(';');
}
