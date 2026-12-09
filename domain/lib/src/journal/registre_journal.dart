import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'entree_journal.dart';
import 'signataire.dart';
import 'stockage_journal.dart';

/// Type réservé aux annulations (R5 : on annule, on ne modifie jamais).
const String typeAnnulation = 'annulation';

/// Clé des données d'une annulation : séquence de l'entrée annulée.
const String cleSequenceAnnulee = 'sequence_annulee';

/// Une opération à inscrire : le registre calcule séquence, chaînage et MAC.
final class OperationAInscrire {
  const OperationAInscrire(this.type, this.donnees);
  final String type;
  final Map<String, Object?> donnees;
}

/// Point de contrôle signé : la chaîne est réputée intègre jusqu'à
/// [sequence]. Permet de ne vérifier que la fin du journal au démarrage
/// (objectif d'ouverture < 2 s). Il détecte aussi une troncature : un
/// journal plus court que le dernier point de contrôle est rompu.
final class PointDeControle {
  const PointDeControle(this.sequence, this.mac, this.signature);

  final int sequence;
  final Uint8List mac;
  final Uint8List signature;

  static Uint8List message(int sequence, List<int> mac) => Uint8List.fromList(
    utf8.encode('point-de-controle|$sequence|${hex(mac)}'),
  );

  /// Forme texte pour le stockage sécurisé.
  String serialiser() => '$sequence:${hex(mac)}:${hex(signature)}';

  static PointDeControle? deserialiser(String texte) {
    final p = texte.split(':');
    if (p.length != 3) return null;
    final seq = int.tryParse(p[0]);
    final mac = _deHex(p[1]);
    final sig = _deHex(p[2]);
    if (seq == null || mac == null || sig == null) return null;
    return PointDeControle(seq, mac, sig);
  }

  static Uint8List? _deHex(String h) {
    if (h.length.isOdd || !RegExp(r'^[0-9a-f]*$').hasMatch(h)) return null;
    return Uint8List.fromList([
      for (var i = 0; i < h.length; i += 2)
        int.parse(h.substring(i, i + 2), radix: 16),
    ]);
  }
}

/// Résultat d'une vérification d'intégrité.
sealed class Integrite {
  const Integrite();
}

final class JournalIntegre extends Integrite {
  const JournalIntegre(this.derniereSequence);
  final int derniereSequence;
}

final class JournalRompu extends Integrite {
  const JournalRompu(this.sequence, this.cause);

  /// Première séquence fautive (ou celle du point de contrôle).
  final int sequence;
  final CauseRupture cause;

  @override
  String toString() => 'JournalRompu(#$sequence, ${cause.name})';
}

enum CauseRupture {
  /// Le MAC ne correspond pas au contenu : entrée modifiée ou forgée.
  macInvalide,

  /// `macPrecedent` ne correspond pas au MAC de l'entrée précédente :
  /// entrée supprimée, insérée ou réordonnée.
  chainageRompu,

  /// Trou ou doublon dans les numéros.
  sequenceDiscontinue,

  /// Horodatage antérieur à celui de l'entrée précédente.
  horodatageRecule,

  /// Le point de contrôle n'est pas signé par la clé du journal.
  pointDeControleInvalide,

  /// Le journal est plus court que le dernier point de contrôle.
  tronque,

  /// Annulation d'une entrée inexistante, déjà annulée ou d'une annulation.
  annulationInvalide,
}

/// Le journal est rompu : aucune écriture n'est acceptée.
final class JournalCorrompu implements Exception {
  const JournalCorrompu(this.rupture);
  final JournalRompu rupture;

  @override
  String toString() => 'JournalCorrompu: $rupture';
}

/// Annulation refusée par les invariants du journal.
final class AnnulationRefusee implements Exception {
  const AnnulationRefusee(this.sequence, this.raison);
  final int sequence;
  final String raison;

  @override
  String toString() => 'AnnulationRefusee(#$sequence): $raison';
}

/// Registre : seule porte d'écriture du journal.
///
/// Calcule séquence, chaînage et MAC, sérialise les écritures, vérifie
/// l'intégrité et tient les invariants d'annulation (R5).
final class RegistreJournal {
  RegistreJournal(this._stockage, this._signataire);

  final StockageJournal _stockage;
  final SignataireJournal _signataire;

  int _derniereSequence = 0;
  Uint8List _dernierMac = macOrigine;
  DateTime? _dernierHorodatage;
  final Set<int> _annulees = {};
  final Set<int> _annulations = {};
  bool _ouvert = false;
  Future<void> _file = Future.value();

  int get derniereSequence => _derniereSequence;

  /// Séquences annulées.
  Set<int> get annulees => Set.unmodifiable(_annulees);

  /// Vérifie le journal et prépare l'écriture. Lève [JournalCorrompu] si
  /// la chaîne est rompue. Voir [verifier] pour [depuis] et [complet].
  Future<void> ouvrir({PointDeControle? depuis, bool complet = false}) async {
    final r = await verifier(depuis: depuis, complet: complet);
    if (r is JournalRompu) throw JournalCorrompu(r);
    _ouvert = true;
  }

  /// Vérifie la chaîne.
  ///
  /// Avec [depuis] (point de contrôle, après validation de sa signature) :
  /// - [complet] faux : ne revérifie que la suite du point de contrôle ;
  /// - [complet] vrai : revérifie tout, et exige en plus que le journal
  ///   contienne l'entrée du point de contrôle (sinon : tronqué).
  Future<Integrite> verifier({
    PointDeControle? depuis,
    bool complet = false,
  }) async {
    var seqAttendue = 1;
    var macPrec = macOrigine;
    DateTime? tsPrec;
    final annulees = <int>{};
    final annulations = <int>{};

    if (depuis != null) {
      final attendu = await _signataire.signer(
        PointDeControle.message(depuis.sequence, depuis.mac),
      );
      if (!egauxTempsConstant(attendu, depuis.signature)) {
        return JournalRompu(
          depuis.sequence,
          CauseRupture.pointDeControleInvalide,
        );
      }
      final ancre = await _stockage.lire(depuis.sequence);
      if (ancre == null) {
        return JournalRompu(depuis.sequence, CauseRupture.tronque);
      }
      if (!egauxTempsConstant(ancre.mac, depuis.mac)) {
        return JournalRompu(depuis.sequence, CauseRupture.chainageRompu);
      }
      // Le contenu de l'ancre doit correspondre à son MAC : sinon on
      // pourrait réécrire l'entrée du point de contrôle en gardant son MAC.
      final macAncre = await _signataire.signer(ancre.octetsSignes);
      if (!egauxTempsConstant(macAncre, ancre.mac)) {
        return JournalRompu(depuis.sequence, CauseRupture.macInvalide);
      }
      if (!complet) {
        // Les annulations antérieures au point de contrôle sont relues
        // sans revérifier les MAC (lecture seule, peu coûteuse).
        await for (final e in _stockage.lireDepuis(1)) {
          if (e.sequence > depuis.sequence) break;
          _noterAnnulation(e, annulees, annulations);
        }
        seqAttendue = depuis.sequence + 1;
        macPrec = ancre.mac;
        tsPrec = ancre.horodatage;
      }
    }

    await for (final e in _stockage.lireDepuis(seqAttendue)) {
      if (e.sequence != seqAttendue) {
        return JournalRompu(seqAttendue, CauseRupture.sequenceDiscontinue);
      }
      final mac = await _signataire.signer(e.octetsSignes);
      if (!egauxTempsConstant(mac, e.mac)) {
        return JournalRompu(e.sequence, CauseRupture.macInvalide);
      }
      if (!egauxTempsConstant(e.macPrecedent, macPrec)) {
        return JournalRompu(e.sequence, CauseRupture.chainageRompu);
      }
      if (tsPrec != null && e.horodatage.isBefore(tsPrec)) {
        return JournalRompu(e.sequence, CauseRupture.horodatageRecule);
      }
      if (!_noterAnnulation(e, annulees, annulations)) {
        return JournalRompu(e.sequence, CauseRupture.annulationInvalide);
      }
      macPrec = e.mac;
      tsPrec = e.horodatage;
      seqAttendue++;
    }

    _derniereSequence = seqAttendue - 1;
    _dernierMac = macPrec;
    _dernierHorodatage = tsPrec;
    _annulees
      ..clear()
      ..addAll(annulees);
    _annulations
      ..clear()
      ..addAll(annulations);
    return JournalIntegre(_derniereSequence);
  }

  bool _noterAnnulation(
    EntreeJournal e,
    Set<int> annulees,
    Set<int> annulations,
  ) {
    if (e.type != typeAnnulation) return true;
    final cible = e.donnees[cleSequenceAnnulee];
    if (cible is! int ||
        cible >= e.sequence ||
        cible < 1 ||
        annulees.contains(cible) ||
        annulations.contains(cible)) {
      return false;
    }
    annulees.add(cible);
    annulations.add(e.sequence);
    return true;
  }

  /// Inscrit [operations] d'un bloc (toutes ou aucune), à l'instant
  /// [horodatage] fourni par l'horloge de confiance.
  Future<List<EntreeJournal>> inscrire(
    List<OperationAInscrire> operations,
    DateTime horodatage,
  ) {
    final c = Completer<List<EntreeJournal>>();
    _file = _file.then((_) async {
      try {
        c.complete(await _inscrire(operations, horodatage));
      } catch (e, st) {
        c.completeError(e, st);
      }
    });
    return c.future;
  }

  Future<List<EntreeJournal>> _inscrire(
    List<OperationAInscrire> operations,
    DateTime horodatage,
  ) async {
    if (!_ouvert) throw StateError('Registre non ouvert : appeler ouvrir().');
    if (!horodatage.isUtc) {
      throw ArgumentError.value(horodatage, 'horodatage', 'doit être en UTC');
    }
    final prec = _dernierHorodatage;
    if (prec != null && horodatage.isBefore(prec)) {
      throw ArgumentError('Horodatage antérieur à la dernière entrée.');
    }
    var seq = _derniereSequence;
    var macPrec = _dernierMac;
    final annulees = {..._annulees};
    final annulations = {..._annulations};
    final entrees = <EntreeJournal>[];
    for (final op in operations) {
      seq++;
      final octets = EntreeJournal.octetsASigner(
        seq,
        horodatage,
        op.type,
        op.donnees,
        macPrec,
      );
      final mac = await _signataire.signer(octets);
      final e = EntreeJournal(
        sequence: seq,
        horodatage: horodatage,
        type: op.type,
        donnees: op.donnees,
        macPrecedent: macPrec,
        mac: mac,
      );
      if (!_noterAnnulation(e, annulees, annulations)) {
        throw AnnulationRefusee(
          e.donnees[cleSequenceAnnulee] is int
              ? e.donnees[cleSequenceAnnulee]! as int
              : -1,
          'entrée inexistante, déjà annulée ou elle-même une annulation',
        );
      }
      entrees.add(e);
      macPrec = mac;
    }
    await _stockage.ajouter(entrees);
    _derniereSequence = seq;
    _dernierMac = macPrec;
    _dernierHorodatage = horodatage;
    _annulees
      ..clear()
      ..addAll(annulees);
    _annulations
      ..clear()
      ..addAll(annulations);
    return entrees;
  }

  /// Point de contrôle signé sur la dernière entrée.
  Future<PointDeControle> pointDeControle() async {
    final sig = await _signataire.signer(
      PointDeControle.message(_derniereSequence, _dernierMac),
    );
    return PointDeControle(_derniereSequence, _dernierMac, sig);
  }

  /// Toutes les entrées, dans l'ordre (pour reconstruire les projections).
  Stream<EntreeJournal> lireTout() => _stockage.lireDepuis(1);
}
