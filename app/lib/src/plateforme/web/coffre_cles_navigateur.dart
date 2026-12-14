import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import 'package:finance_data/finance_data.dart';
import 'package:web/web.dart' as web;

/// Valeur du coffre illisible (altérée, ou clé du navigateur perdue).
///
/// Comme sur Android (`resetOnError: false`), on lève une erreur plutôt que
/// de renvoyer `null` : une clé de base « absente » serait régénérée et la
/// base deviendrait illisible pour toujours.
final class CoffreNavigateurIllisible implements Exception {
  const CoffreNavigateurIllisible(this.nom);
  final String nom;

  @override
  String toString() => 'CoffreNavigateurIllisible($nom)';
}

/// [CoffreCles] du navigateur (ADR 0012).
///
/// Il n'y a pas de Keystore sur le web. Au mieux :
/// - une clé AES-256-GCM WebCrypto **non exportable**, rangée dans IndexedDB
///   (le script de la page peut s'en servir, pas la lire) ;
/// - chaque valeur chiffrée sous cette clé, avec son nom en donnée associée
///   (on ne peut pas échanger deux valeurs).
///
/// Limites (ADR 0012) : quiconque exécute du script sur l'origine peut
/// déchiffrer ; le profil du navigateur peut être copié puis remis en place
/// (retour en arrière). D'où la voie d'urgence fermée sur le web.
final class CoffreClesNavigateur implements CoffreCles {
  CoffreClesNavigateur({this.nomBase = 'finance-coffre'});

  final String nomBase;
  static const String _magasin = 'coffre';
  static const String _nomCle = '__cle_v1';

  Future<web.IDBDatabase>? _base;
  Future<web.CryptoKey>? _cle;

  Future<web.IDBDatabase> get _db => _base ??= _ouvrir();

  Future<web.IDBDatabase> _ouvrir() async {
    final requete = web.window.indexedDB.open(nomBase, 1);
    requete.onupgradeneeded = ((web.Event _) {
      final db = requete.result! as web.IDBDatabase;
      if (!db.objectStoreNames.contains(_magasin)) {
        db.createObjectStore(_magasin);
      }
    }).toJS;
    return (await _attendre(requete))! as web.IDBDatabase;
  }

  Future<web.CryptoKey> get _cleCoffre => _cle ??= _obtenirCle();

  Future<web.CryptoKey> _obtenirCle() async {
    final existante = await _lireBrut(_nomCle);
    if (existante != null) {
      if (!existante.isA<web.CryptoKey>()) {
        throw const CoffreNavigateurIllisible(_nomCle);
      }
      return existante as web.CryptoKey;
    }
    final cle =
        (await web.window.crypto.subtle
                .generateKey(
                  {'name': 'AES-GCM', 'length': 256}.jsify()! as JSObject,
                  false, // non exportable
                  ['encrypt'.toJS, 'decrypt'.toJS].toJS,
                )
                .toDart)!
            as web.CryptoKey;
    // `add` et non `put` : si un autre onglet a créé la clé entre-temps,
    // l'écriture échoue et on relit la sienne.
    try {
      await _ecrireBrut(_nomCle, cle, ajout: true);
      return cle;
    } on Object {
      final autre = await _lireBrut(_nomCle);
      if (autre == null || !autre.isA<web.CryptoKey>()) rethrow;
      return autre as web.CryptoKey;
    }
  }

  @override
  Future<String?> lire(String nom) async {
    final brut = await _lireBrut(_cleValeur(nom));
    if (brut == null) return null;
    if (!brut.isA<JSUint8Array>()) throw CoffreNavigateurIllisible(nom);
    final octets = (brut as JSUint8Array).toDart;
    if (octets.length < 12 + 16) throw CoffreNavigateurIllisible(nom);
    try {
      final clair = await web.window.crypto.subtle
          .decrypt(
            _params(nom, octets.sublist(0, 12)),
            await _cleCoffre,
            octets.sublist(12).toJS,
          )
          .toDart;
      return utf8.decode((clair! as JSArrayBuffer).toDart.asUint8List());
    } on Object {
      throw CoffreNavigateurIllisible(nom);
    }
  }

  @override
  Future<void> ecrire(String nom, String valeur) async {
    final iv = Uint8List(12);
    web.window.crypto.getRandomValues(iv.toJS);
    final chiffre = await web.window.crypto.subtle
        .encrypt(
          _params(nom, iv),
          await _cleCoffre,
          Uint8List.fromList(utf8.encode(valeur)).toJS,
        )
        .toDart;
    final ct = (chiffre! as JSArrayBuffer).toDart.asUint8List();
    final tout = Uint8List(iv.length + ct.length)
      ..setAll(0, iv)
      ..setAll(iv.length, ct);
    await _ecrireBrut(_cleValeur(nom), tout.toJS);
  }

  @override
  Future<void> supprimer(String nom) async {
    final tx = (await _db).transaction(_magasin.toJS, 'readwrite');
    tx.objectStore(_magasin).delete(_cleValeur(nom).toJS);
    await _terminee(tx);
  }

  /// Les valeurs ne peuvent pas porter le nom réservé à la clé.
  static String _cleValeur(String nom) => 'v:$nom';

  /// Paramètres AES-GCM (absents de `package:web`) : IV de 96 bits, nom de
  /// l'entrée en donnée associée.
  static JSObject _params(String nom, Uint8List iv) => JSObject()
    ..['name'] = 'AES-GCM'.toJS
    ..['iv'] = iv.toJS
    ..['additionalData'] = Uint8List.fromList(utf8.encode(nom)).toJS;

  Future<JSAny?> _lireBrut(String cle) async {
    final tx = (await _db).transaction(_magasin.toJS, 'readonly');
    return _attendre(tx.objectStore(_magasin).get(cle.toJS));
  }

  Future<void> _ecrireBrut(
    String cle,
    JSAny valeur, {
    bool ajout = false,
  }) async {
    final tx = (await _db).transaction(_magasin.toJS, 'readwrite');
    final magasin = tx.objectStore(_magasin);
    if (ajout) {
      magasin.add(valeur, cle.toJS);
    } else {
      magasin.put(valeur, cle.toJS);
    }
    await _terminee(tx);
  }

  static Future<JSAny?> _attendre(web.IDBRequest r) {
    final c = Completer<JSAny?>();
    r
      ..onsuccess = ((web.Event _) => c.complete(r.result)).toJS
      ..onerror = ((web.Event e) {
        e.preventDefault();
        c.completeError(StateError('IndexedDB : ${r.error?.name}'));
      }).toJS;
    return c.future;
  }

  /// Attend la validation durable de la transaction.
  static Future<void> _terminee(web.IDBTransaction tx) {
    final c = Completer<void>();
    tx
      ..oncomplete = ((web.Event _) => c.complete()).toJS
      ..onerror = ((web.Event _) {
        if (!c.isCompleted) {
          c.completeError(StateError('IndexedDB : ${tx.error?.name}'));
        }
      }).toJS
      ..onabort = ((web.Event _) {
        if (!c.isCompleted) c.completeError(StateError('IndexedDB : abandon'));
      }).toJS;
    return c.future;
  }
}
