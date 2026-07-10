import 'package:flutter_foreground_task/flutter_foreground_task.dart';

/// Minimal task handler — the actual DICOM listening happens natively in
/// Kotlin (DicomListenerPlugin), so this handler only exists to satisfy the
/// plugin's requirement of a registered TaskHandler; it does no periodic
/// work of its own.
@pragma('vm:entry-point')
void dicomForegroundTaskCallback() {
  FlutterForegroundTask.setTaskHandler(_DicomTaskHandler());
}

class _DicomTaskHandler extends TaskHandler {
  @override
  void onStart(DateTime timestamp, sendPort) {}

  @override
  void onRepeatEvent(DateTime timestamp, sendPort) {}

  @override
  void onDestroy(DateTime timestamp, sendPort) {}
}

/// Wraps flutter_foreground_task to show the persistent "Waiting for
/// scanner..." notification while [DicomListenerNotifier] is listening,
/// updating its text as files/studies are received.
class ForegroundTaskService {
  static const _channelId = 'sudarad_dicom_listener';

  static void init() {
    FlutterForegroundTask.init(
      androidNotificationOptions: AndroidNotificationOptions(
        channelId: _channelId,
        channelName: 'DICOM Listener',
        channelDescription: 'Shows while Sudarad is listening for incoming DICOM studies.',
        channelImportance: NotificationChannelImportance.LOW,
        priority: NotificationPriority.LOW,
        isSticky: true,
      ),
      iosNotificationOptions: const IOSNotificationOptions(),
      foregroundTaskOptions: const ForegroundTaskOptions(
        interval: 5000,
        isOnceEvent: true,
        autoRunOnBoot: false,
        allowWakeLock: true,
      ),
    );
  }

  static Future<void> start({String text = 'Waiting for scanner...'}) async {
    await FlutterForegroundTask.requestNotificationPermission();
    await FlutterForegroundTask.startService(
      notificationTitle: 'Sudarad',
      notificationText: text,
      callback: dicomForegroundTaskCallback,
    );
  }

  static Future<void> updateText(String text) {
    return FlutterForegroundTask.updateService(notificationTitle: 'Sudarad', notificationText: text);
  }

  static Future<void> stop() => FlutterForegroundTask.stopService();
}
