import Flutter
import MachO
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var observateurs: [NSObjectProtocol] = []

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    observerVoileConfidentialite()
    // Rappels d'échéance (flutter_local_notifications, ADR 0014).
    UNUserNotificationCenter.current().delegate = self
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "SecuritePlateforme") {
      SecuritePlateforme.register(with: registrar)
    }
  }

  /// Écran masqué dans le sélecteur d'apps (CDC « Sécurité ») : iOS prend
  /// la capture juste après la désactivation de la scène, avant que Flutter
  /// ait pu redessiner. Le voile natif est posé tout de suite.
  private func observerVoileConfidentialite() {
    let centre = NotificationCenter.default
    observateurs.append(
      centre.addObserver(
        forName: UIScene.willDeactivateNotification, object: nil, queue: .main
      ) { note in
        VoileConfidentialite.poser(sur: note.object as? UIWindowScene)
      })
    observateurs.append(
      centre.addObserver(
        forName: UIScene.didActivateNotification, object: nil, queue: .main
      ) { note in
        VoileConfidentialite.retirer(de: note.object as? UIWindowScene)
      })
  }
}

enum VoileConfidentialite {
  private static let marque = 0x4653_5443

  static func poser(sur scene: UIWindowScene?) {
    guard let scene = scene else { return }
    for fenetre in scene.windows where fenetre.viewWithTag(marque) == nil {
      let voile = UIView(frame: fenetre.bounds)
      voile.tag = marque
      voile.backgroundColor = .systemBackground
      voile.autoresizingMask = [.flexibleWidth, .flexibleHeight]
      fenetre.addSubview(voile)
    }
  }

  static func retirer(de scene: UIWindowScene?) {
    guard let scene = scene else { return }
    for fenetre in scene.windows {
      fenetre.viewWithTag(marque)?.removeFromSuperview()
    }
  }
}

/// Canal « finance_stricte/securite » : réglages natifs appelés depuis Dart.
final class SecuritePlateforme: NSObject, FlutterPlugin {
  static func register(with registrar: FlutterPluginRegistrar) {
    let canal = FlutterMethodChannel(
      name: "finance_stricte/securite", binaryMessenger: registrar.messenger())
    registrar.addMethodCallDelegate(SecuritePlateforme(), channel: canal)
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "exclureDeLaSauvegarde":
      // Base exclue de la sauvegarde iCloud / iTunes (revue lot 0, n° 4).
      guard let chemin = call.arguments as? String else {
        result(FlutterError(code: "argument", message: nil, details: nil))
        return
      }
      var url = URL(fileURLWithPath: chemin)
      var valeurs = URLResourceValues()
      valeurs.isExcludedFromBackup = true
      do {
        try url.setResourceValues(valeurs)
        result(nil)
      } catch {
        result(FlutterError(code: "exclusion", message: nil, details: nil))
      }
    case "indicesIntegrite":
      // Q21 : indices jailbreak (ADR 0015). Aucune donnée personnelle.
      result(SondeJailbreak.indices())
    default:
      result(FlutterMethodNotImplemented)
    }
  }
}

/// Q21 : détection jailbreak sans bibliothèque tierce ni réseau (ADR 0015).
/// Contournable par un attaquant déterminé : ce n'est pas un MAS-R complet.
/// Renvoie les noms de `IndiceCompromission` côté Dart.
enum SondeJailbreak {
  private static let chemins = [
    "/Applications/Cydia.app", "/Applications/Sileo.app",
    "/Applications/Zebra.app", "/Applications/Filza.app",
    "/var/jb", "/var/binpack", "/usr/libexec/cydia", "/usr/sbin/sshd",
    "/bin/bash", "/etc/apt", "/private/var/lib/apt",
    "/Library/MobileSubstrate/MobileSubstrate.dylib",
    "/usr/lib/libhooker.dylib", "/usr/lib/TweakInject",
    "/.installed_dopamine", "/.bootstrapped",
  ]

  private static let bibliotheques = [
    "frida", "mobilesubstrate", "substrateloader", "libhooker",
    "tweakinject", "substitute", "cephei", "ellekit",
  ]

  static func indices() -> [String] {
    #if targetEnvironment(simulator)
      return []
    #else
      var indices: [String] = []
      if chemins.contains(where: { FileManager.default.fileExists(atPath: $0) }) {
        indices.append("jailbreak")
      }
      if ecritureHorsBacASable() { indices.append("ecritureHorsBacASable") }
      if injectionChargee() { indices.append("outilInjection") }
      return indices
    #endif
  }

  /// Une app hors jailbreak ne peut pas écrire hors de son bac à sable.
  private static func ecritureHorsBacASable() -> Bool {
    let chemin = "/private/finance_stricte_sonde.txt"
    do {
      try "x".write(toFile: chemin, atomically: true, encoding: .utf8)
      try? FileManager.default.removeItem(atPath: chemin)
      return true
    } catch {
      return false
    }
  }

  private static func injectionChargee() -> Bool {
    for i in 0..<_dyld_image_count() {
      guard let nom = _dyld_get_image_name(i) else { continue }
      let chemin = String(cString: nom).lowercased()
      if bibliotheques.contains(where: { chemin.contains($0) }) { return true }
    }
    return false
  }
}
