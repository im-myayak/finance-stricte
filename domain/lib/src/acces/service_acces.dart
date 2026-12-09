import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import '../horloge/horloge_de_confiance.dart';
import '../journal/entree_journal.dart';
import '../ports/stockage_securise.dart';
import '../regles/evenements.dart';
import 'politique_pin.dart';

/// Port : dérivation lente du PIN (Argon2id, couche données).
abstract interface class DeriveurPin {
  /// Identifiant des paramètres, mémorisé avec l'empreinte pour pouvoir les
  /// durcir plus tard sans casser les PIN existants.
  String get parametres;

  Future<Uint8List> deriver(String pin, Uint8List sel);
}

/// Port : secret protégé par la biométrie, adossé à une clé Keystore /
/// Keychain qui exige une authentification biométrique à chaque lecture.
abstract interface class CoffreBiometrique {
  /// Le téléphone a une biométrie forte enrôlée.
  Future<bool> disponible();

  Future<void> enregistrer(String jeton);

  /// Jeton après authentification biométrique, `null` si annulée ou refusée.
  Future<String?> lire();

  Future<void> effacer();
}

/// Résultat d'une saisie de PIN.
sealed class ResultatPin {
  const ResultatPin();
}

final class PinAccepte extends ResultatPin {
  const PinAccepte();
}

final class PinIncorrect extends ResultatPin {
  const PinIncorrect({required this.essaisAvantAttente, this.bloqueJusqua});

  /// Essais restants avant la première attente (0 une fois les attentes
  /// commencées).
  final int essaisAvantAttente;

  /// Fin de l'attente imposée par cet échec, s'il y en a une.
  final DateTime? bloqueJusqua;
}

/// Trop d'échecs : aucune saisie n'est testée avant [jusqua].
final class AccesBloque extends ResultatPin {
  const AccesBloque(this.jusqua);
  final DateTime jusqua;
}

/// Accès à l'app (US-01) : PIN 6 chiffres, biométrie en option,
/// 5 échecs puis attente croissante.
///
/// Tout l'état (empreinte, compteur d'échecs, fin d'attente, empreinte du
/// jeton biométrique) vit dans le stockage sécurisé : désinstaller ou
/// effacer les données de l'app ne contourne rien sans perdre les données.
final class ServiceAcces {
  ServiceAcces({
    required this._stockage,
    required this._horloge,
    required this._deriveur,
    this._biometrie,
    Random? aleatoire,
  }) : _aleatoire = aleatoire ?? Random.secure();

  static const String clePin = 'acces.pin';
  static const String cleEchecs = 'acces.echecs';
  static const String cleBloqueJusqua = 'acces.bloque_jusqua_us';
  static const String cleBiometrie = 'acces.biometrie';
  static const String cleDerniereReinitialisation = 'acces.reinitialisation';

  /// US-01 : 5 échecs, puis attente croissante.
  static const int echecsAvantAttente = 5;
  static const Duration premiereAttente = Duration(seconds: 30);
  static const Duration attenteMaximale = Duration(hours: 1);

  final StockageSecurise _stockage;
  final HorlogeDeConfiance _horloge;
  final DeriveurPin _deriveur;
  final CoffreBiometrique? _biometrie;
  final Random _aleatoire;

  /// Attente imposée après le [echecs]-ième échec consécutif : 30 s au 5e,
  /// doublée à chaque échec suivant, plafonnée à 1 h.
  static Duration attentePour(int echecs) {
    if (echecs < echecsAvantAttente) return Duration.zero;
    final rang = echecs - echecsAvantAttente;
    if (rang >= 7) return attenteMaximale;
    final a = premiereAttente * (1 << rang);
    return a > attenteMaximale ? attenteMaximale : a;
  }

  Future<bool> pinDefini() async => await _stockage.lire(clePin) != null;

  /// Premier lancement : refuse d'écraser un PIN existant.
  Future<void> definirPremierPin(String pin) async {
    if (await pinDefini()) throw StateError('Un PIN est déjà défini.');
    await _enregistrerPin(pin);
  }

  /// Attente en cours, ou `null`.
  Future<AccesBloque?> blocageEnCours() async {
    final jusqua = await _bloqueJusqua();
    if (jusqua == null) return null;
    final t = await _horloge.instantMinimal();
    return t.isBefore(jusqua) ? AccesBloque(jusqua) : null;
  }

  Future<ResultatPin> verifierPin(String pin) async {
    final bloque = await blocageEnCours();
    if (bloque != null) return bloque;
    final brut = await _stockage.lire(clePin);
    if (brut == null) throw StateError('Aucun PIN défini.');

    // L'échec est compté AVANT le calcul : tuer l'app pendant la
    // vérification ne rend pas un essai gratuit.
    final echecs = await _echecs() + 1;
    await _stockage.ecrire(cleEchecs, '$echecs');

    if (await _correspond(pin, brut)) {
      await _stockage.ecrire(cleEchecs, '0');
      await _stockage.supprimer(cleBloqueJusqua);
      return const PinAccepte();
    }
    final attente = attentePour(echecs);
    DateTime? jusqua;
    if (attente > Duration.zero) {
      jusqua = (await _horloge.instantMinimal()).add(attente);
      await _stockage.ecrire(
        cleBloqueJusqua,
        '${jusqua.microsecondsSinceEpoch}',
      );
    }
    return PinIncorrect(
      essaisAvantAttente: max(0, echecsAvantAttente - echecs),
      bloqueJusqua: jusqua,
    );
  }

  /// Change le PIN en prouvant l'ancien (compte comme une saisie).
  Future<ResultatPin> changerPin(String ancien, String nouveau) async {
    validerNouveauPin(nouveau);
    final r = await verifierPin(ancien);
    if (r is PinAccepte) await _enregistrerPin(nouveau);
    return r;
  }

  /// Q16 : nouveau PIN après validation par la personne de confiance.
  ///
  /// [preuve] est l'entrée `pin_reinitialise` que le moteur vient
  /// d'inscrire (code TOTP vérifié, usage unique). Une preuve déjà servie
  /// est refusée.
  Future<void> reinitialiserPin(String nouveau, EntreeJournal preuve) async {
    if (preuve.type != Ev.pinReinitialise) {
      throw ArgumentError.value(preuve.type, 'preuve', 'pas une preuve Q16');
    }
    final derniere = int.tryParse(
      await _stockage.lire(cleDerniereReinitialisation) ?? '',
    );
    if (derniere != null && preuve.sequence <= derniere) {
      throw ArgumentError.value(preuve.sequence, 'preuve', 'déjà utilisée');
    }
    validerNouveauPin(nouveau);
    await _stockage.ecrire(cleDerniereReinitialisation, '${preuve.sequence}');
    await _enregistrerPin(nouveau);
    await _stockage.ecrire(cleEchecs, '0');
    await _stockage.supprimer(cleBloqueJusqua);
  }

  // ----- Biométrie (option) -----

  Future<bool> biometrieDisponible() async =>
      await _biometrie?.disponible() ?? false;

  Future<bool> biometrieActive() async =>
      _biometrie != null && await _stockage.lire(cleBiometrie) != null;

  /// Enrôle un jeton aléatoire derrière la biométrie. À n'appeler qu'une
  /// fois l'utilisateur authentifié par son PIN.
  Future<void> activerBiometrie() async {
    final bio = _biometrie;
    if (bio == null || !await bio.disponible()) {
      throw StateError('Biométrie indisponible.');
    }
    final jeton = hex(_aleas(32));
    await bio.enregistrer(jeton);
    await _stockage.ecrire(cleBiometrie, _empreinte(jeton));
  }

  /// `true` si la biométrie a libéré le bon jeton.
  Future<bool> deverrouillerParBiometrie() async {
    final bio = _biometrie;
    final attendue = await _stockage.lire(cleBiometrie);
    if (bio == null || attendue == null) return false;
    final jeton = await bio.lire();
    if (jeton == null) return false;
    final ok = egauxTempsConstant(
      utf8.encode(_empreinte(jeton)),
      utf8.encode(attendue),
    );
    if (ok) {
      await _stockage.ecrire(cleEchecs, '0');
      await _stockage.supprimer(cleBloqueJusqua);
    }
    return ok;
  }

  Future<void> desactiverBiometrie() async {
    await _stockage.supprimer(cleBiometrie);
    await _biometrie?.effacer();
  }

  /// Q16 sans personne de confiance : efface l'accès avec les données.
  /// Ne touche ni au quota d'urgence, ni aux codes consommés, ni à
  /// l'horloge (Q17).
  Future<void> effacer() async {
    await desactiverBiometrie();
    for (final c in [clePin, cleEchecs, cleBloqueJusqua]) {
      await _stockage.supprimer(c);
    }
  }

  // ----- Interne -----

  Future<int> _echecs() async =>
      int.tryParse(await _stockage.lire(cleEchecs) ?? '') ?? 0;

  Future<DateTime?> _bloqueJusqua() async {
    final us = int.tryParse(await _stockage.lire(cleBloqueJusqua) ?? '');
    return us == null
        ? null
        : DateTime.fromMicrosecondsSinceEpoch(us, isUtc: true);
  }

  Future<void> _enregistrerPin(String pin) async {
    validerNouveauPin(pin);
    final sel = _aleas(16);
    final empreinte = await _deriveur.deriver(pin, sel);
    await _stockage.ecrire(
      clePin,
      '${_deriveur.parametres}\$${hex(sel)}\$${hex(empreinte)}',
    );
  }

  Future<bool> _correspond(String pin, String brut) async {
    final p = brut.split(r'$');
    // Paramètres inconnus ou valeur illisible : jamais accepté.
    if (p.length != 3 || p[0] != _deriveur.parametres) return false;
    final sel = _deHex(p[1]);
    final attendue = _deHex(p[2]);
    if (sel == null || attendue == null) return false;
    final calculee = await _deriveur.deriver(pin, sel);
    return egauxTempsConstant(calculee, attendue);
  }

  Uint8List _aleas(int n) =>
      Uint8List.fromList(List.generate(n, (_) => _aleatoire.nextInt(256)));

  static String _empreinte(String jeton) =>
      sha256.convert(utf8.encode(jeton)).toString();

  static Uint8List? _deHex(String h) {
    if (h.isEmpty || h.length.isOdd || !RegExp(r'^[0-9a-f]+$').hasMatch(h)) {
      return null;
    }
    return Uint8List.fromList([
      for (var i = 0; i < h.length; i += 2)
        int.parse(h.substring(i, i + 2), radix: 16),
    ]);
  }
}
