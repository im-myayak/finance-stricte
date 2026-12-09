import 'dart:convert';
import 'dart:typed_data';

import 'json_canonique.dart';

/// Une entrée du journal en ajout seul (R5).
///
/// Immuable. [mac] = HMAC-SHA256 de [octetsSignes], qui incluent
/// [macPrecedent] : chaque entrée est chaînée à la précédente.
final class EntreeJournal {
  EntreeJournal({
    required this.sequence,
    required this.horodatage,
    required this.type,
    required Map<String, Object?> donnees,
    required Uint8List macPrecedent,
    required Uint8List mac,
  }) : donnees = Map.unmodifiable(donnees),
       macPrecedent = Uint8List.fromList(macPrecedent),
       mac = Uint8List.fromList(mac) {
    if (!horodatage.isUtc) {
      throw ArgumentError.value(horodatage, 'horodatage', 'doit être en UTC');
    }
  }

  /// Numéro d'ordre, à partir de 1, sans trou.
  final int sequence;

  /// Instant d'inscription (horloge de confiance), UTC.
  final DateTime horodatage;

  /// Type d'opération (ex. `depense_saisie`).
  final String type;

  /// Données de l'opération, sérialisables en JSON canonique.
  final Map<String, Object?> donnees;

  final Uint8List macPrecedent;
  final Uint8List mac;

  /// Octets couverts par le MAC.
  Uint8List get octetsSignes =>
      octetsASigner(sequence, horodatage, type, donnees, macPrecedent);

  static Uint8List octetsASigner(
    int sequence,
    DateTime horodatage,
    String type,
    Map<String, Object?> donnees,
    Uint8List macPrecedent,
  ) => Uint8List.fromList(
    utf8.encode(
      jsonCanonique({
        'v': 1,
        'seq': sequence,
        'ts': horodatage.microsecondsSinceEpoch,
        'type': type,
        'donnees': donnees,
        'prev': hex(macPrecedent),
      }),
    ),
  );

  /// Opaque : les données peuvent contenir des montants.
  @override
  String toString() => 'EntreeJournal(#$sequence, $type)';
}

/// MAC « précédent » de la première entrée.
final Uint8List macOrigine = Uint8List(32);

String hex(List<int> octets) =>
    octets.map((o) => o.toRadixString(16).padLeft(2, '0')).join();

/// Comparaison en temps constant (pas de fuite par le temps de réponse).
bool egauxTempsConstant(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  var diff = 0;
  for (var i = 0; i < a.length; i++) {
    diff |= a[i] ^ b[i];
  }
  return diff == 0;
}
