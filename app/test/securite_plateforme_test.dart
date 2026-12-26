// Contrôles de configuration plateforme (MASVS-STORAGE / MASVS-PLATFORM).
// Lus directement dans les fichiers du projet pour casser la CI si un
// réglage de sécurité est retiré par mégarde.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _lire(String chemin) => File(chemin).readAsStringSync();

void main() {
  group('Android', () {
    final manifeste = _lire('android/app/src/main/AndroidManifest.xml');

    test('sauvegarde système désactivée', () {
      expect(manifeste, contains('android:allowBackup="false"'));
      expect(manifeste, contains('android:fullBackupContent="false"'));
    });

    test('transfert d’appareil à appareil exclu (Android 12+)', () {
      expect(
        manifeste,
        contains('android:dataExtractionRules="@xml/data_extraction_rules"'),
      );
      final regles = _lire(
        'android/app/src/main/res/xml/data_extraction_rules.xml',
      );
      for (final section in ['cloud-backup', 'device-transfer']) {
        final bloc = RegExp(
          '<$section>(.*?)</$section>',
          dotAll: true,
        ).firstMatch(regles)!.group(1)!;
        for (final domaine in ['root', 'file', 'database', 'sharedpref']) {
          expect(
            bloc,
            contains('<exclude domain="$domaine" />'),
            reason: '$section doit exclure $domaine',
          );
        }
      }
    });

    test('pas de trafic en clair autorisé', () {
      expect(manifeste, isNot(contains('usesCleartextTraffic="true"')));
    });

    test('réseau : HTTPS seulement, autorités du système seulement', () {
      // Seul usage : l'heure réseau (Q19, ADR 0011).
      expect(manifeste, contains('android.permission.INTERNET'));
      expect(manifeste, contains('android:usesCleartextTraffic="false"'));
      expect(
        manifeste,
        contains(
          'android:networkSecurityConfig="@xml/network_security_config"',
        ),
      );
      final config = _lire(
        'android/app/src/main/res/xml/network_security_config.xml',
      );
      expect(config, contains('cleartextTrafficPermitted="false"'));
      expect(config, contains('<certificates src="system" />'));
      expect(config, isNot(contains('src="user"')));
    });

    test('écran masqué et captures interdites (FLAG_SECURE)', () {
      final activite = _lire(
        'android/app/src/main/kotlin/com/yaya/financestricte/'
        'finance_stricte/MainActivity.kt',
      );
      expect(activite, contains('WindowManager.LayoutParams.FLAG_SECURE'));
      expect(activite, contains('FlutterFragmentActivity'));
    });

    test('Q21 : sonde root branchée sur le canal, paquets déclarés', () {
      final activite = _lire(
        'android/app/src/main/kotlin/com/yaya/financestricte/'
        'finance_stricte/MainActivity.kt',
      );
      expect(activite, contains('"indicesIntegrite"'));
      final sonde = _lire(
        'android/app/src/main/kotlin/com/yaya/financestricte/'
        'finance_stricte/SondeRoot.kt',
      );
      final paquets = RegExp(
        r'val PAQUETS_ROOT = listOf\((.*?)\)',
        dotAll: true,
      ).firstMatch(sonde)!.group(1)!;
      for (final p in RegExp(r'"([a-z0-9_.]+)"').allMatches(paquets)) {
        expect(
          manifeste,
          contains('<package android:name="${p.group(1)}" />'),
          reason: 'visibilité Android 11+',
        );
      }
      expect(sonde, contains('"erreurSonde"'));
    });

    test('version publiée : R8 et signature hors dépôt', () {
      final gradle = _lire('android/app/build.gradle.kts');
      expect(gradle, contains('isMinifyEnabled = true'));
      expect(gradle, contains('isShrinkResources = true'));
      expect(gradle, contains('key.properties'));
      expect(gradle, isNot(contains('signingConfigs.getByName("debug")')));
      expect(_lire('android/.gitignore'), contains('key.properties'));
    });

    test('biométrie déclarée', () {
      expect(manifeste, contains('android.permission.USE_BIOMETRIC'));
    });

    test('aucune activité exportée hormis le point d’entrée', () {
      final exportees = RegExp(r'android:exported="true"')
          .allMatches(manifeste)
          .length;
      expect(exportees, 1);
    });
  });

  group('Stockage de la clé', () {
    final source = _lire('lib/src/coffre_cles_securise.dart');

    test(
      'Android : pas d’effacement silencieux du stockage en cas d’erreur',
      () {
        expect(source, contains('resetOnError: false'));
      },
    );

    test('iOS : clé liée à l’appareil, jamais synchronisée', () {
      expect(
        source,
        contains('KeychainAccessibility.first_unlock_this_device'),
      );
      expect(source, contains('synchronizable: false'));
    });
  });

  group('Biométrie liée au Keystore / Keychain', () {
    final source = _lire('lib/src/plateforme/coffre_biometrique.dart');

    test('Android : clé exigeant la biométrie forte à chaque lecture', () {
      expect(source, contains('AndroidOptions.biometric('));
      expect(source, contains('enforceBiometrics: true'));
      expect(source, contains('requireBiometricsPerOperation: true'));
      expect(source, contains('AndroidBiometricType.strongBiometricOnly'));
      expect(source, contains('resetOnError: false'));
    });

    test(
      'iOS : biométrie actuelle, appareil seulement, jamais synchronisé',
      () {
        expect(source, contains('AccessControlFlag.biometryCurrentSet'));
        expect(source, contains('KeychainAccessibility.passcode'));
        expect(source, contains('synchronizable: false'));
      },
    );
  });

  group('iOS', () {
    final delegue = _lire('ios/Runner/AppDelegate.swift');

    test('base exclue de la sauvegarde iCloud', () {
      expect(delegue, contains('isExcludedFromBackup = true'));
      expect(
        _lire('lib/src/fournisseurs.dart'),
        contains('exclureDeLaSauvegarde(emplacement.chemin)'),
      );
    });

    test('Q21 : sonde jailbreak branchée sur le canal', () {
      expect(delegue, contains('case "indicesIntegrite"'));
      expect(delegue, contains('enum SondeJailbreak'));
    });

    test('voile natif dans le sélecteur d’apps', () {
      expect(delegue, contains('UIScene.willDeactivateNotification'));
    });

    test('usage de Face ID déclaré', () {
      expect(
        _lire('ios/Runner/Info.plist'),
        contains('NSFaceIDUsageDescription'),
      );
    });
  });

  group('Q22 : plantages', () {
    test('aucune sortie console Flutter en version publiée', () {
      final capture = _lire('lib/src/plantages.dart');
      expect(
        capture,
        contains('if (afficherEnDebug) FlutterError.presentError'),
      );
      expect(capture, contains('afficherEnDebug = kDebugMode'));
      expect(_lire('lib/main.dart'), contains('installerCapturePlantages('));
    });

    test('journal exclu d’iCloud', () {
      expect(
        _lire('lib/src/plateforme/fichier_plantages.dart'),
        contains('exclureDeLaSauvegarde(f.path)'),
      );
    });
  });

  group('Web (ADR 0012)', () {
    final index = _lire('web/index.html');
    final csp = RegExp(
      r'http-equiv="Content-Security-Policy" content="([^"]+)"',
    ).firstMatch(index)!.group(1)!;

    test('CSP : tout depuis l’origine, ni eval ni script en ligne', () {
      expect(csp, contains("default-src 'self'"));
      expect(csp, contains("script-src 'self' 'wasm-unsafe-eval';"));
      expect(csp, contains("connect-src 'self';"));
      expect(csp, contains("object-src 'none'"));
      expect(csp, contains("base-uri 'self'"));
      expect(csp, isNot(contains("'unsafe-eval'")));
      expect(csp, isNot(contains('http')));
      expect(index, isNot(contains(RegExp(r'<script>'))));
    });

    test('politique de confidentialité : page statique, aucun script', () {
      final page = _lire('web/confidentialite.html');
      expect(page, contains("default-src 'none'"));
      expect(page, isNot(contains('<script')));
      expect(page, contains('Données collectées : aucune'));
    });

    test('pas d’affichage dans un cadre (pas d’en-tête possible)', () {
      expect(index, contains('src="garde.js"'));
      expect(_lire('web/garde.js'), contains('window.top !== window.self'));
    });

    test('WebAssembly seulement : pas de repli JavaScript (int64)', () {
      final amorce = _lire('web/flutter_bootstrap.js');
      expect(amorce, contains("b.compileTarget === 'dart2wasm'"));
      expect(amorce, contains('_flutter.supportsDart2Wasm'));
    });

    test('service worker : le contrôle de l’heure va au réseau', () {
      final sw = _lire('web/sw.js');
      expect(sw, contains("requete.cache === 'no-store'"));
      expect(sw, contains('url.origin !== self.location.origin'));
    });

    test('voie d’urgence fermée, pas de biométrie', () {
      final web = _lire('lib/src/plateforme/cablage_web.dart');
      expect(web, contains('const bool urgenceAutorisee = false;'));
      expect(web, contains('Future<bool> disponible() async => false;'));
      expect(
        _lire('lib/src/plateforme/cablage_natif.dart'),
        contains('const bool urgenceAutorisee = true;'),
      );
    });

    test('coffre : clé WebCrypto non exportable, nom en donnée associée', () {
      final coffre = _lire(
        'lib/src/plateforme/web/coffre_cles_navigateur.dart',
      );
      expect(coffre, contains('false, // non exportable'));
      expect(coffre, contains("..['additionalData']"));
    });
  });
}
