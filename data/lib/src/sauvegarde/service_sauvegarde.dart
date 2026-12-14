import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:finance_domain/finance_domain.dart';

import '../acces/deriveur_argon2id.dart';
import '../base/base_finance.dart';
import '../chiffrement/cle_base.dart';
import '../chiffrement/cle_journal.dart';
import '../chiffrement/ouverture_chiffree.dart';
import '../journal/stockage_journal_drift.dart';
import 'format_sauvegarde.dart';

/// Le journal de la sauvegarde ne se vérifie pas avec sa propre clé.
final class SauvegardeCorrompue implements Exception {
  const SauvegardeCorrompue(this.rupture);
  final JournalRompu? rupture;

  @override
  String toString() => 'SauvegardeCorrompue(${rupture ?? 'contenu'})';
}

/// Sauvegarde déchiffrée et dont le journal complet a été revérifié.
final class SauvegardeVerifiee {
  SauvegardeVerifiee._(
    this.creeLe,
    this.entrees,
    this._cleJournal,
    this.pointDeControle,
  );

  final DateTime creeLe;
  final List<EntreeJournal> entrees;
  final List<int> _cleJournal;
  final PointDeControle? pointDeControle;

  int get nombreOperations => entrees.length;
  DateTime? get derniereOperation =>
      entrees.isEmpty ? null : entrees.last.horodatage;

  @override
  String toString() => 'SauvegardeVerifiee(${entrees.length} entrées)';
}

/// Export et restauration chiffrés (US-10, ADR 0010).
///
/// La sauvegarde contient le journal complet (source de vérité) et la clé
/// HMAC, sans laquelle il serait invérifiable sur un autre téléphone. Le
/// tout est chiffré par AES-256-GCM sous une clé Argon2id du mot de passe.
final class ServiceSauvegarde {
  ServiceSauvegarde({
    this.kdf = ParametresArgon2id.sauvegarde,
    this._aleatoire,
  });

  static const int formatContenu = 1;

  /// Clés du coffre posées pendant une restauration (reprise sur incident).
  static const String cleEnAttente = 'restauration.cle_journal';
  static const String pdcEnAttente = 'restauration.point_de_controle';

  final ParametresArgon2id kdf;
  final Random? _aleatoire;

  /// Chiffre le journal [journal]. Refuse d'exporter un journal rompu.
  Future<Uint8List> exporter({
    required StockageJournal journal,
    required List<int> cleJournal,
    required String motDePasse,
    required DateTime maintenant,
  }) async {
    validerMotDePasseSauvegarde(motDePasse);
    final copie = StockageJournalEnMemoire();
    final entrees = await journal.lireDepuis(1).toList();
    await copie.ajouter(entrees);
    final registre = RegistreJournal(copie, SignataireHmacSha256(cleJournal));
    final r = await registre.verifier();
    if (r is JournalRompu) throw JournalCorrompu(r);
    final pdc = entrees.isEmpty ? null : await registre.pointDeControle();
    final contenu = {
      'format': formatContenu,
      'cree_le_us': maintenant.toUtc().microsecondsSinceEpoch,
      'cle_journal': hex(cleJournal),
      'point_de_controle': pdc?.serialiser(),
      'entrees': [
        for (final e in entrees)
          [
            e.sequence,
            e.horodatage.microsecondsSinceEpoch,
            e.type,
            e.donnees,
            hex(e.macPrecedent),
            hex(e.mac),
          ],
      ],
    };
    return EnveloppeSauvegarde.chiffrer(
      utf8.encode(jsonEncode(contenu)),
      motDePasse,
      p: kdf,
      aleatoire: _aleatoire,
    );
  }

  /// Déchiffre et revérifie tout le journal avec la clé de la sauvegarde.
  Future<SauvegardeVerifiee> lire(Uint8List fichier, String motDePasse) async {
    final clair = await EnveloppeSauvegarde.dechiffrer(fichier, motDePasse);
    final (creeLe, cle, pdc, entrees) = _decoder(clair);
    final stockage = StockageJournalEnMemoire();
    try {
      await stockage.ajouter(entrees);
    } on SequenceInattendue {
      throw const SauvegardeCorrompue(null);
    }
    final r = await RegistreJournal(
      stockage,
      SignataireHmacSha256(cle),
    ).verifier(depuis: pdc, complet: true);
    if (r is JournalRompu) throw SauvegardeCorrompue(r);
    if ((r as JournalIntegre).derniereSequence != (pdc?.sequence ?? 0)) {
      // Entrées ajoutées après le point de contrôle de la sauvegarde.
      throw SauvegardeCorrompue(
        JournalRompu(r.derniereSequence, CauseRupture.pointDeControleInvalide),
      );
    }
    return SauvegardeVerifiee._(creeLe, entrees, cle, pdc);
  }

  (DateTime, List<int>, PointDeControle?, List<EntreeJournal>) _decoder(
    List<int> clair,
  ) {
    try {
      final c = jsonDecode(utf8.decode(clair)) as Map<String, Object?>;
      if (c['format'] != formatContenu) {
        throw const SauvegardeIllisible('format de contenu inconnu');
      }
      final cle = GestionnaireCleJournal.depuisHex(c['cle_journal']! as String);
      if (cle == null) throw const SauvegardeCorrompue(null);
      final pdcBrut = c['point_de_controle'] as String?;
      final pdc = pdcBrut == null
          ? null
          : PointDeControle.deserialiser(pdcBrut) ??
                (throw const SauvegardeCorrompue(null));
      final entrees = [
        for (final l in (c['entrees']! as List).cast<List<Object?>>())
          EntreeJournal(
            sequence: l[0]! as int,
            horodatage: DateTime.fromMicrosecondsSinceEpoch(
              l[1]! as int,
              isUtc: true,
            ),
            type: l[2]! as String,
            donnees: (l[3]! as Map).cast<String, Object?>(),
            macPrecedent: _octets(l[4]! as String),
            mac: _octets(l[5]! as String),
          ),
      ];
      return (
        DateTime.fromMicrosecondsSinceEpoch(
          c['cree_le_us']! as int,
          isUtc: true,
        ),
        cle,
        pdc,
        entrees,
      );
    } on SauvegardeIllisible {
      rethrow;
    } on SauvegardeCorrompue {
      rethrow;
    } catch (_) {
      // Contenu authentique (GCM) mais mal formé : produit par un autre
      // outil que l'app, avec le bon mot de passe.
      throw const SauvegardeCorrompue(null);
    }
  }

  static Uint8List _octets(String h) {
    if (h.length.isOdd || !RegExp(r'^[0-9a-f]*$').hasMatch(h)) {
      throw const FormatException();
    }
    return Uint8List.fromList([
      for (var i = 0; i < h.length; i += 2)
        int.parse(h.substring(i, i + 2), radix: 16),
    ]);
  }

  /// Remplace la base [fichierBase] par le contenu de [s].
  ///
  /// La base courante doit être fermée. Q17 : le quota d'urgence, les codes
  /// de confiance consommés et l'horloge restent dans le coffre, intacts ;
  /// seuls la clé du journal et le point de contrôle sont remplacés.
  ///
  /// Reprise sur incident : la nouvelle base est écrite et revérifiée à
  /// côté, puis la clé et le point de contrôle sont posés « en attente »
  /// avant l'échange des fichiers ; [finaliserRestauration] termine le
  /// travail au prochain démarrage si l'app est tuée entre-temps.
  Future<void> restaurer(
    SauvegardeVerifiee s, {
    required File fichierBase,
    required CleBase cleBase,
    required CoffreCles coffre,
  }) async {
    final tmp = _temporaire(fichierBase);
    _supprimerAvecAnnexes(tmp);
    final base = BaseFinance(ouvrirBaseChiffree(tmp, cleBase));
    try {
      final stockage = StockageJournalDrift(base);
      for (var i = 0; i < s.entrees.length; i += 500) {
        await stockage.ajouter(
          s.entrees.sublist(i, min(i + 500, s.entrees.length)),
        );
      }
      final r = await RegistreJournal(
        stockage,
        SignataireHmacSha256(s._cleJournal),
      ).verifier(depuis: s.pointDeControle, complet: true);
      if (r is JournalRompu) throw SauvegardeCorrompue(r);
    } finally {
      await base.close();
    }
    await coffre.ecrire(pdcEnAttente, s.pointDeControle?.serialiser() ?? '');
    await coffre.ecrire(cleEnAttente, hex(s._cleJournal));
    await finaliserRestauration(fichierBase: fichierBase, coffre: coffre);
  }

  /// Termine une restauration interrompue. Sans effet s'il n'y en a pas.
  /// À appeler avant d'ouvrir la base.
  static Future<void> finaliserRestauration({
    required File fichierBase,
    required CoffreCles coffre,
  }) async {
    final cle = await coffre.lire(cleEnAttente);
    final pdc = await coffre.lire(pdcEnAttente);
    final tmp = _temporaire(fichierBase);
    if (cle == null || pdc == null) {
      // Restauration abandonnée avant l'échange : rien n'a changé.
      _supprimerAvecAnnexes(tmp);
      return;
    }
    if (tmp.existsSync()) {
      _supprimerAvecAnnexes(fichierBase);
      tmp.renameSync(fichierBase.path);
    }
    final octets = GestionnaireCleJournal.depuisHex(cle);
    if (octets == null) throw const CleJournalCorrompue();
    await GestionnaireCleJournal(coffre).remplacer(octets);
    if (pdc.isEmpty) {
      await coffre.supprimer(MoteurRegles.clePointDeControle);
    } else {
      await coffre.ecrire(MoteurRegles.clePointDeControle, pdc);
    }
    await coffre.supprimer(cleEnAttente);
    await coffre.supprimer(pdcEnAttente);
  }

  static File _temporaire(File base) => File('${base.path}.restauration');

  static void _supprimerAvecAnnexes(File f) {
    for (final suffixe in ['', '-journal', '-wal', '-shm']) {
      final x = File('${f.path}$suffixe');
      if (x.existsSync()) x.deleteSync();
    }
  }
}
