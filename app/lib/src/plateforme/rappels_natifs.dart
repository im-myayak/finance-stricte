import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import 'rappels.dart';

/// Android et iOS : notifications planifiées par le système, qui sonnent
/// même app fermée. Android : alarme inexacte (aucune permission d'alarme
/// exacte), replanifiée au redémarrage par le plugin.
final class RappelsNatifs implements PlanificateurRappels {
  RappelsNatifs([FlutterLocalNotificationsPlugin? plugin])
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;
  Future<void>? _init;

  static const _canal = AndroidNotificationDetails(
    'echeances',
    'Échéances',
    channelDescription: 'Rappel la veille d’une échéance fixe',
    importance: Importance.defaultImportance,
    priority: Priority.defaultPriority,
    // Nom et montant (choix de Yaya, ADR 0014) : sur un écran verrouillé
    // sécurisé, Android n'en montre que le nom de l'app si le téléphone
    // masque les contenus sensibles.
    visibility: NotificationVisibility.private,
  );

  static const _details = NotificationDetails(
    android: _canal,
    iOS: DarwinNotificationDetails(),
  );

  Future<void> _initialiser() => _init ??= _plugin
      .initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
          iOS: DarwinInitializationSettings(
            requestAlertPermission: false,
            requestBadgePermission: false,
            requestSoundPermission: false,
          ),
        ),
      )
      .then((_) {});

  @override
  bool get disponible => true;

  @override
  Future<bool> autorise() async {
    await _initialiser();
    if (defaultTargetPlatform == TargetPlatform.android) {
      return await _plugin
              .resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin
              >()
              ?.areNotificationsEnabled() ??
          false;
    }
    final p = await _plugin
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >()
        ?.checkPermissions();
    return p?.isEnabled ?? false;
  }

  @override
  Future<bool> demanderAutorisation() async {
    await _initialiser();
    if (defaultTargetPlatform == TargetPlatform.android) {
      return await _plugin
              .resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin
              >()
              ?.requestNotificationsPermission() ??
          false;
    }
    return await _plugin
            .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin
            >()
            ?.requestPermissions(alert: true, sound: true) ??
        false;
  }

  @override
  Future<void> remplacer(List<RappelPlanifie> rappels) async {
    await _initialiser();
    await _plugin.cancelAll();
    for (final r in rappels) {
      await _plugin.zonedSchedule(
        id: r.id,
        scheduledDate: tz.TZDateTime.from(r.quand, tz.UTC),
        notificationDetails: _details,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        title: r.titre,
        body: r.corps,
      );
    }
  }
}
