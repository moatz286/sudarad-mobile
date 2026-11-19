import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// Local (device-only) push notifications — used to alert the technician
/// when the native DICOM listener finishes receiving a study, even if the
/// app is backgrounded. Distinct from FCM (remote push for study
/// assignment/report-ready/deadline events), which requires a configured
/// Firebase project.
class LocalNotificationService {
  LocalNotificationService._();
  static final LocalNotificationService instance = LocalNotificationService._();

  final _plugin = FlutterLocalNotificationsPlugin();
  bool _initialized = false;

  /// Called with the payload (an in-app route) when the user taps a local
  /// notification. Set by the app shell once the router exists; read lazily,
  /// so it may be assigned after [init].
  void Function(String payload)? onTapPayload;

  // Matches the raw resource at android/app/src/main/res/raw/notification.wav
  // (no extension — Android raw resource names are referenced bare).
  static const _customSound = RawResourceAndroidNotificationSound('notification');

  /// Registers the plugin with the platform. Idempotent — safe to call from
  /// multiple call sites (each `show*` method also calls it lazily).
  Future<void> init() async {
    if (_initialized) return;
    const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
    const iosSettings = DarwinInitializationSettings();
    await _plugin.initialize(
      settings: const InitializationSettings(android: androidSettings, iOS: iosSettings),
      onDidReceiveNotificationResponse: (response) {
        final payload = response.payload;
        if (payload != null && payload.isNotEmpty) onTapPayload?.call(payload);
      },
    );
    _initialized = true;
  }

  /// Shows the "Study received" notification once a DICOM transfer
  /// completes. Notification ID is derived from [studyUID]'s hash so a
  /// repeat completion for the same study updates the existing
  /// notification instead of stacking duplicates.
  Future<void> showStudyReceived({required String studyUID, required int fileCount}) async {
    if (!_initialized) await init();
    const androidDetails = AndroidNotificationDetails(
      'sudarad_studies_received',
      'Studies Received',
      channelDescription: 'Notifies when a new DICOM study finishes transferring',
      importance: Importance.high,
      priority: Priority.high,
      playSound: true,
      sound: _customSound,
    );
    const details = NotificationDetails(
      android: androidDetails,
      iOS: DarwinNotificationDetails(), // custom iOS sound needs bundling via Xcode - out of current scope
    );
    await _plugin.show(
      id: studyUID.hashCode,
      title: 'Study received',
      body: '$fileCount file${fileCount == 1 ? '' : 's'} received — tap to link and upload',
      notificationDetails: details,
    );
  }

  /// Surfaces a remote FCM message that arrived while the app was
  /// foregrounded (Android does not show these automatically in that case).
  Future<void> showGeneric({required String title, required String body, String? payload}) async {
    if (!_initialized) await init();
    const androidDetails = AndroidNotificationDetails(
      'sudarad_remote_push',
      'Sudarad Notifications',
      channelDescription: 'Study assignment, report-ready, and deadline alerts',
      importance: Importance.high,
      priority: Priority.high,
      playSound: true,
      sound: _customSound,
    );
    const details = NotificationDetails(
      android: androidDetails,
      iOS: DarwinNotificationDetails(), // custom iOS sound needs bundling via Xcode - out of current scope
    );
    await _plugin.show(
      id: DateTime.now().millisecondsSinceEpoch ~/ 1000,
      title: title,
      body: body,
      notificationDetails: details,
      payload: payload,
    );
  }
}
