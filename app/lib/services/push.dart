/// Firebase Cloud Messaging: topic subscriptions and incoming notices.
///
/// The backend sends Android a data-only message (see backend/bantay/notify.py),
/// so this code decides whether to show an alert, in every app state:
///   foreground  -> FirebaseMessaging.onMessage
///   background / terminated -> firebaseBackgroundHandler, in its own isolate
/// On iOS the system shows the APNs alert while the app is in the background;
/// the notice is added to the Alerts tab when the user taps it or opens the
/// app while it arrives.
library;

import 'dart:convert';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/widgets.dart';

import '../data/store.dart';
import '../l10n/strings.dart';
import '../logic/relevance.dart';
import '../models/areas.dart';
import '../models/outage.dart';
import 'notifications.dart';

class Incoming {
  const Incoming(this.alert, this.relevance);

  final ReceivedAlert alert;
  final Relevance relevance;
}

/// Reads a push's data, checks it against the user's towns and saves it to
/// the Alerts tab. Returns null for pushes that are malformed or for a town
/// the user no longer follows.
Future<Incoming?> receivePush(Map<String, dynamic> data, Store store, AreaDirectory dir, {DateTime? now}) async {
  final muni = data['municipality'];
  final raw = data['outage'];
  if (muni is! String || raw is! String) return null;
  final Outage outage;
  try {
    outage = Outage.fromJson(jsonDecode(raw) as Map<String, dynamic>);
  } on Object {
    return null;
  }
  final area = outage.areaFor(muni);
  final follow = (await store.follows()).where((f) => f.municipality == muni).firstOrNull;
  if (area == null || follow == null) return null;

  final relevance = relevanceFor(outage, area, follow, dir);
  final alert = ReceivedAlert(receivedAt: now ?? DateTime.now(), municipality: muni, outage: outage);
  await store.addToInbox(alert);
  return Incoming(alert, relevance);
}

/// Runs in a background isolate when a push arrives and the app is not in
/// the foreground (Android). Must be a top-level function.
@pragma('vm:entry-point')
Future<void> firebaseBackgroundHandler(RemoteMessage message) async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp();
  await Push.handle(message, display: true);
}

/// Topic for test notices; debug builds only.
const testTopic = 'ileco1_test';

class Push {
  /// False when Firebase is not configured in this build.
  static bool available = false;

  /// Bumped when an alert is added, so the Alerts tab reloads.
  static final inboxChanged = ValueNotifier<int>(0);

  /// Inbox id of the alert that opened the app, if any.
  static String? launchAlertId;

  static Future<void> init() async {
    await LocalNotifications.init();
    launchAlertId = await LocalNotifications.launchPayload();
    try {
      await Firebase.initializeApp();
      available = true;
    } on Object catch (e) {
      debugPrint('Firebase not available: $e');
      return;
    }
    FirebaseMessaging.onBackgroundMessage(firebaseBackgroundHandler);
    FirebaseMessaging.onMessage.listen((m) => handle(m, display: true));
    // iOS: the user tapped the system's alert.
    FirebaseMessaging.onMessageOpenedApp.listen((m) async {
      final a = await handle(m, display: false);
      if (a != null) LocalNotifications.taps.add(a.alert.id);
    });
    final initial = await FirebaseMessaging.instance.getInitialMessage();
    if (initial != null) {
      launchAlertId = (await handle(initial, display: false))?.alert.id ?? launchAlertId;
    }
  }

  static Future<Incoming?> handle(RemoteMessage m, {required bool display}) async {
    final store = Store();
    final incoming = await receivePush(m.data, store, await loadAreas());
    if (incoming == null) return null;
    inboxChanged.value++;
    final r = incoming.relevance;
    if (display && r.status.shouldAlert) {
      final o = incoming.alert.outage;
      final test = m.from == '/topics/$testTopic' ? '[TEST] ' : '';
      await LocalNotifications.show(
        incoming.alert.id,
        test + strings.notificationTitle(o, r.municipality),
        strings.notificationBody(o, r),
      );
    }
    return incoming;
  }

  /// Asks to show notifications (Android 13+, iOS). True if allowed.
  static Future<bool> requestPermission() async {
    if (!available) return false;
    final s = await FirebaseMessaging.instance.requestPermission();
    return s.authorizationStatus == AuthorizationStatus.authorized ||
        s.authorizationStatus == AuthorizationStatus.provisional;
  }

  static Future<bool> notificationsAllowed() async {
    if (!available) return false;
    final s = await FirebaseMessaging.instance.getNotificationSettings();
    return s.authorizationStatus != AuthorizationStatus.denied;
  }

  /// Subscribes to the followed towns' topics and unsubscribes from the rest.
  /// Safe to call often; failures are retried on the next call.
  static Future<void> syncTopics(List<Follow> follows, AreaDirectory dir, Store store) async {
    if (!available) return;
    final fm = FirebaseMessaging.instance;
    final want = {
      for (final f in follows) ?dir.byName(f.municipality)?.topic,
      // Test notices from backend/tools/send_test_push.py; never in release builds.
      if (kDebugMode) testTopic,
    };
    final have = await store.subscribedTopics();
    final now = <String>{};
    for (final t in have.difference(want)) {
      try {
        await fm.unsubscribeFromTopic(t);
      } on Object catch (e) {
        debugPrint('unsubscribe $t failed: $e');
        now.add(t); // try again next time
      }
    }
    for (final t in want) {
      try {
        await fm.subscribeToTopic(t);
        now.add(t);
      } on Object catch (e) {
        // On iOS this fails until the APNs token arrives; retried next launch.
        debugPrint('subscribe $t failed: $e');
      }
    }
    await store.setSubscribedTopics(now);
  }
}
