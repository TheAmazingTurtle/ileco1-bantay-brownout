/// Alerts the app shows itself (Android always; iOS while the app is open).
library;

import 'dart:async';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../l10n/strings.dart';

const channelId = 'outage_alerts'; // also in AndroidManifest.xml

class LocalNotifications {
  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _ready = false;

  /// Inbox ids of alerts the user tapped while the app was running.
  static final taps = StreamController<String>.broadcast();

  static Future<void> init() async {
    if (_ready) return;
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        // Permission is asked through firebase_messaging after onboarding.
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
      onDidReceiveNotificationResponse: (r) {
        if (r.payload case final id?) taps.add(id);
      },
    );
    await _plugin
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(AndroidNotificationChannel(
          channelId,
          strings.channelName,
          description: strings.channelDescription,
          importance: Importance.high,
        ));
    _ready = true;
  }

  /// The inbox id of the alert that launched the app, if any.
  static Future<String?> launchPayload() async {
    final d = await _plugin.getNotificationAppLaunchDetails();
    return (d?.didNotificationLaunchApp ?? false) ? d?.notificationResponse?.payload : null;
  }

  /// Shows an alert; tapping it opens the inbox item [id].
  static Future<void> show(String id, String title, String body) async {
    await init();
    await _plugin.show(
      id: id.hashCode & 0x7fffffff, // same notice again replaces the old alert
      title: title,
      body: body,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          channelId,
          strings.channelName,
          channelDescription: strings.channelDescription,
          importance: Importance.high,
          priority: Priority.high,
          styleInformation: BigTextStyleInformation(body),
        ),
        iOS: const DarwinNotificationDetails(),
      ),
      payload: id,
    );
  }
}
