// Ce qui dépend de la plateforme : téléphone (Keystore / Keychain, fichier)
// ou navigateur (IndexedDB, WebCrypto ; ADR 0012).
export 'cablage_natif.dart' if (dart.library.js_interop) 'cablage_web.dart';
