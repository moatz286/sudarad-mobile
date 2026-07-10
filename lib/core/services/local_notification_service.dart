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

  // Matches the raw resource at android/app/src/main/res/raw/notification.wav
  // (no extension — Android raw resource names are referenced bare).
  static const _customSound = RawResourceAndroidNotificationSound('notification');

  Future<void> init() async {
    if (_initialized) return;
    const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
    const iosSettings = DarwinInitializationSettings();
    await _plugin.initialize(
      const InitializationSettings(android: androidSettings, iOS: iosSettings),
    );
    _initialized = true;
  }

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
      studyUID.hashCode,
      'Study received',
      '$fileCount file${fileCount == 1 ? '' : 's'} received — tap to link and upload',
      details,
    );
  }

  /// Surfaces a remote FCM message that arrived while the app was
  /// foregrounded (Android does not show these automatically in that case).
  Future<void> showGeneric({required String title, required String body}) async {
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
    await _plugin.show(DateTime.now().millisecondsSinceEpoch ~/ 1000, title, body, details);
  }
}
