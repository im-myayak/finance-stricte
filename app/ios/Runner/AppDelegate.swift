import Flutter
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
    default:
      result(FlutterMethodNotImplemented)
    }
  }
}
