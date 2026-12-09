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

    test('pas de permission INTERNET en release', () {
      // L'app est hors-ligne en V1 ; la vérification d'heure réseau (Q19)
      // l'ajoutera explicitement, avec une ADR.
      expect(manifeste, isNot(contains('android.permission.INTERNET')));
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
}
