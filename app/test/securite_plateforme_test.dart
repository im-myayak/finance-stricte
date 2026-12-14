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
        contains('exclureDeLaSauvegarde(fichier)'),
      );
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
}
