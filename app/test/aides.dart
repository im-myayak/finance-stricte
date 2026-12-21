import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:finance_data/finance_data.dart';
import 'package:finance_domain/finance_domain.dart';
import 'package:finance_stricte/src/application.dart';
import 'package:finance_stricte/src/fournisseurs.dart';
import 'package:finance_stricte/src/gardien_session.dart';
import 'package:finance_stricte/src/plateforme/fichiers.dart';
import 'package:finance_stricte/src/plateforme/rappels.dart';
import 'package:finance_stricte/src/plateforme/securite_plateforme.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

final class CoffreMemoire implements CoffreCles {
  final Map<String, String> valeurs = {};
  @override
  Future<String?> lire(String nom) async => valeurs[nom];
  @override
  Future<void> ecrire(String nom, String valeur) async => valeurs[nom] = valeur;
  @override
  Future<void> supprimer(String nom) async => valeurs.remove(nom);
}

final class DeriveurFaux implements DeriveurPin {
  @override
  String get parametres => 'faux';
  @override
  Future<Uint8List> deriver(String pin, Uint8List sel) async =>
      Uint8List.fromList(sha256.convert([...sel, ...utf8.encode(pin)]).bytes);
}

final class BiometrieFausse implements CoffreBiometrique {
  bool presente = false;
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

final class PlateformeFausse implements SecuritePlateforme {
  @override
  Future<void> exclureDeLaSauvegarde(_) async {}
}

final class FichiersFaux implements SelecteurFichiers {
  Uint8List? aChoisir;
  final Map<String, Uint8List> enregistres = {};
  @override
  Future<Uint8List?> choisir() async => aChoisir;
  @override
  Future<bool> enregistrer(
    String nom,
    Uint8List octets, {
    String titre = '',
  }) async {
    enregistres[nom] = octets;
    return true;
  }
}

final class RappelsFaux implements PlanificateurRappels {
  List<RappelPlanifie> planifies = [];
  bool autorises = false;
  int demandes = 0;
  @override
  bool get disponible => true;
  @override
  Future<bool> autorise() async => autorises;
  @override
  Future<bool> demanderAutorisation() async {
    demandes++;
    return autorises = true;
  }

  @override
  Future<void> remplacer(List<RappelPlanifie> rappels) async =>
      planifies = List.of(rappels);
}

final class Systeme implements HeureSysteme {
  DateTime t = DateTime.now().toUtc();
  @override
  DateTime maintenant() => t;
}

final class SansReseau implements HeureReseau {
  @override
  Future<DateTime?> heureReseau() async => null;
}

/// Une app complète, sans plateforme : coffre, biométrie, fichiers et
/// horloges en mémoire ; moteur sur un journal en mémoire.
final class Banc {
  final coffre = CoffreMemoire();
  final bio = BiometrieFausse();
  final fichiers = FichiersFaux();
  final rappels = RappelsFaux();
  final sys = Systeme();
  final journal = StockageJournalEnMemoire();
  Duration monotone = Duration.zero;
  Object? erreurMoteur;

  /// Secret TOTP de la personne de confiance « mama ».
  static final secretMama = List<int>.generate(20, (i) => i + 1);

  HorlogeDeConfiance horloge() => HorlogeDeConfiance(
    systeme: sys,
    reseau: SansReseau(),
    stockage: coffre,
    ecartTolere: const Duration(minutes: 10),
    toleranceRecul: const Duration(seconds: 5),
  );

  Future<MoteurRegles> moteur() async {
    final e = erreurMoteur;
    if (e != null) throw e;
    final m = MoteurRegles(
      registre: RegistreJournal(
        journal,
        await GestionnaireCleJournal(coffre).signataire(),
      ),
      horloge: horloge(),
      verificateur: VerificateurTotp(coffre),
      stockage: coffre,
    );
    await m.ouvrir();
    return m;
  }

  ServiceAcces acces() => ServiceAcces(
    stockage: coffre,
    horloge: horloge(),
    deriveur: DeriveurFaux(),
    biometrie: bio,
  );

  /// Configuration et désignation de « mama » (Q16).
  Future<void> designerMama() async {
    final m = await moteur();
    await m.executer(const Configurer(jourDePaie: 25, minimumEpargnePct: 20));
    coffre.valeurs[VerificateurTotp.cleSecret('mama')] = hex(secretMama);
    await m.executer(
      DesignerPersonneDeConfiance(id: 'mama', nom: 'Maman', code: codeMama()),
    );
    sys.t = sys.t.add(const Duration(minutes: 1));
  }

  String codeMama() =>
      VerificateurTotp.code(secretMama, VerificateurTotp.pasA(sys.t));

  Widget app() => ProviderScope(
    overrides: [
      coffreClesProvider.overrideWithValue(coffre),
      coffreBiometriqueProvider.overrideWithValue(bio),
      securitePlateformeProvider.overrideWithValue(PlateformeFausse()),
      selecteurFichiersProvider.overrideWithValue(fichiers),
      planificateurRappelsProvider.overrideWithValue(rappels),
      deriveurPinProvider.overrideWithValue(DeriveurFaux()),
      heureSystemeProvider.overrideWithValue(sys),
      heureReseauProvider.overrideWithValue(SansReseau()),
      moteurProvider.overrideWith((ref) => moteur()),
      minuterieProvider.overrideWithValue(
        MinuterieVerrouillage(monotone: () => monotone),
      ),
    ],
    child: const ApplicationFinance(),
  );
}

/// Tape un code sur le pavé.
Future<void> taper(WidgetTester tester, String pin) async {
  for (final c in pin.split('')) {
    await tester.tap(find.bySemanticsLabel(c).last);
    await tester.pump();
  }
  await tester.pump();
  await tester.pump();
}

/// Laisse les futures en mémoire se terminer (pas de pumpAndSettle : les
/// indicateurs de progression tournent sans fin).
Future<void> attendre(WidgetTester tester, [int fois = 10]) async {
  for (var i = 0; i < fois; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}
