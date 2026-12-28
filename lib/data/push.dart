import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// A message that arrives while the app is closed: Firebase shows it itself.
@pragma('vm:entry-point')
Future<void> epsilonBackgroundMessage(RemoteMessage message) async {}

/// Push notifications. They start only when Firebase is configured in the app
/// (google-services.json on Android, GoogleService-Info.plist on iOS).
class FirebasePush {
  static bool ready = false;
  static String? token;

  /// The signed-in student. The app usually loads the account before Firebase
  /// has its token (it waits for the permission dialog and the network), so
  /// the token is saved as soon as both are known, whichever comes last.
  static String? _userId;

  /// Shows a message that arrives while the app is open (Firebase shows
  /// nothing by itself then). Set by main.dart to a local notification.
  static void Function(String id, String title, String body)? showInApp;

  /// Ids already shown, so a message is never shown twice.
  static final Set<String> _shown = {};

  static Future<void> init() async {
    if (kIsWeb) return;
    try {
      await Firebase.initializeApp();
      FirebaseMessaging.onBackgroundMessage(epsilonBackgroundMessage);
      final messaging = FirebaseMessaging.instance;
      await messaging.requestPermission();
      await messaging.setForegroundNotificationPresentationOptions(
        alert: true,
        badge: true,
        sound: true,
      );

      // APNs registration is asynchronous on Apple devices. FCM requests
      // made before its token arrives fail with apns-token-not-set.
      if (defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.macOS) {
        while (await messaging.getAPNSToken() == null) {
          await Future<void>.delayed(const Duration(seconds: 1));
        }
      }
      token = await messaging.getToken();
      // Every installed app joins the topic «all», signed in or not, so the
      // daily messages and the admin's announcements reach everyone.
      try {
        await messaging.subscribeToTopic('all');
      } on Object catch (e) {
        debugPrint('Push topic not joined: $e');
      }
      messaging.onTokenRefresh.listen((t) {
        token = t;
        unawaited(_save());
      });
      FirebaseMessaging.onMessage.listen((m) {
        final n = m.notification;
        if (n == null) return;
        // iOS shows it itself (options above); Android needs a local one.
        if (defaultTargetPlatform != TargetPlatform.android) return;
        final id = m.messageId ?? '${n.title}|${n.body}';
        if (!_shown.add(id)) return;
        showInApp?.call(id, n.title ?? 'Epsilon', n.body ?? '');
      });
      ready = true;
      unawaited(_save());
    } on Object catch (e) {
      debugPrint('Push notifications are off: $e');
    }
  }

  /// Saves this device's token on the user's row, so the server can send to it.
  static Future<void> saveFor(String userId) async {
    _userId = userId;
    await _save();
  }

  static Future<void> _save() async {
    final userId = _userId;
    final t = token;
    if (userId == null || !ready || t == null || t.isEmpty) return;
    try {
      await Supabase.instance.client
          .from('users')
          .update({
            'push_token': t,
            'push_project_id': Firebase.app().options.projectId,
          })
          .eq('id', userId);
    } on Object catch (e) {
      debugPrint('Push token not saved: $e');
    }
  }
}
