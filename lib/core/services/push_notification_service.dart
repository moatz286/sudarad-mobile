import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import '../api/notifications_api.dart';
import '../models/notification.dart';
import 'local_notification_service.dart';

/// FCM remote push (study assigned, report ready, deadline warnings) — sent
/// server-side by the same Firebase project the backend already uses
/// (`FCM_PROJECT_ID=sudarad-6cc9f` in the backend's .env). This class only
/// handles the receiving side: init, token registration, and showing a
/// local notification for messages that arrive while the app is foregrounded
/// (FCM does not surface those automatically on Android).
class PushNotificationService {
  PushNotificationService._();
  static final PushNotificationService instance = PushNotificationService._();

  final _notificationsApi = NotificationsApi();
  bool _listenersAttached = false;

  /// Initializes the Firebase SDK. Must be called once, before any other
  /// Firebase-backed API (including this class) is used.
  static Future<void> initFirebase() => Firebase.initializeApp();

  /// Call once the user is authenticated — registers the current device
  /// token with the backend and keeps it in sync on refresh.
  Future<void> registerToken() async {
    try {
      final settings = await FirebaseMessaging.instance.requestPermission();
      if (settings.authorizationStatus == AuthorizationStatus.denied) return;

      // FCM 17 deprecates getToken/onTokenRefresh in favour of Firebase
      // Installation IDs (register/onRegistered). Migrating changes what the
      // backend receives, so keep the token flow until the API is updated.
      // ignore: deprecated_member_use
      final token = await FirebaseMessaging.instance.getToken();
      if (token != null) {
        await _notificationsApi.registerFcmToken(token);
      }

      if (!_listenersAttached) {
        _listenersAttached = true;
        // ignore: deprecated_member_use
        FirebaseMessaging.instance.onTokenRefresh.listen((newToken) {
          _notificationsApi.registerFcmToken(newToken);
        });
        FirebaseMessaging.onMessage.listen(_onForegroundMessage);
      }
    } catch (_) {
      // Push registration is best-effort — the app remains fully usable
      // without it (in-app notification polling still works).
    }
  }

  /// Call on logout — best-effort tells the backend to stop sending push to
  /// this device's current FCM token. Swallows all errors since logout must
  /// proceed regardless.
  Future<void> unregisterToken() async {
    try {
      // ignore: deprecated_member_use
      final token = await FirebaseMessaging.instance.getToken();
      if (token != null) await _notificationsApi.unregisterFcmToken();
    } catch (_) {
      // Best-effort on logout too.
    }
  }

  /// FCM delivers foreground messages silently on Android (no system tray
  /// entry), so this manually surfaces one via [LocalNotificationService]
  /// to match background-delivery behavior.
  void _onForegroundMessage(RemoteMessage message) {
    final title = message.notification?.title ?? 'Sudarad';
    final body = message.notification?.body ?? '';
    LocalNotificationService.instance
        .showGeneric(title: title, body: body, payload: routeForMessage(message.data));
  }

  /// The in-app route a push should open, if any (consultation pushes carry
  /// `type` + `consultationId` in their data payload).
  static String? routeForMessage(Map<String, dynamic> data) =>
      notificationRoute(type: data['type'] as String?, data: data);

  bool _tapHandlersAttached = false;

  /// Routes taps on a push to [onOpenRoute]: one that opens the app from the
  /// background, and the one that cold-started it. [onOpenRoute] receives the
  /// route and whether the app was cold-started by the tap. Safe to call more
  /// than once; best-effort (no Firebase → nothing to attach).
  Future<void> attachTapHandlers(void Function(String route, {required bool coldStart}) onOpenRoute) async {
    if (_tapHandlersAttached) return;
    try {
      FirebaseMessaging.onMessageOpenedApp.listen((message) {
        final route = routeForMessage(message.data);
        if (route != null) onOpenRoute(route, coldStart: false);
      });
      _tapHandlersAttached = true;
      final initial = await FirebaseMessaging.instance.getInitialMessage();
      final route = initial == null ? null : routeForMessage(initial.data);
      if (route != null) onOpenRoute(route, coldStart: true);
    } catch (_) {
      // No Firebase app (tests, unsupported platform): taps just open the app.
    }
  }
}
