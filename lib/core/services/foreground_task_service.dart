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
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {}

  @override
  void onRepeatEvent(DateTime timestamp) {}

  @override
  Future<void> onDestroy(DateTime timestamp, bool isTimeout) async {}
}

/// Wraps flutter_foreground_task to show the persistent "Uploading
/// study..." notification while a study is being uploaded to the backend
/// (see [UploadQueueNotifier]). The "Waiting for scanner..." notification is a
/// separate, native foreground service — DicomForegroundService.
class ForegroundTaskService {
  static const _channelId = 'sudarad_dicom_listener';

  /// Registers the low-importance/low-priority Android notification channel
  /// used for the sticky "listening" notification. Call once at app
  /// startup, before [start].
  static void init() {
    FlutterForegroundTask.init(
      androidNotificationOptions: AndroidNotificationOptions(
        channelId: _channelId,
        channelName: 'DICOM Listener',
        channelDescription: 'Shows while Sudarad is listening for incoming DICOM studies.',
        channelImportance: NotificationChannelImportance.LOW,
        priority: NotificationPriority.LOW,
      ),
      iosNotificationOptions: const IOSNotificationOptions(),
      foregroundTaskOptions: ForegroundTaskOptions(
        eventAction: ForegroundTaskEventAction.once(),
        autoRunOnBoot: false,
        allowWakeLock: true,
      ),
    );
  }

  /// Requests notification permission (Android 13+) and starts the
  /// foreground service, promoting the DICOM listener to a process
  /// Android is much less likely to kill while backgrounded.
  static Future<void> start({String text = 'Waiting for scanner...'}) async {
    await FlutterForegroundTask.requestNotificationPermission();
    await FlutterForegroundTask.startService(
      notificationTitle: 'Sudarad',
      notificationText: text,
      callback: dicomForegroundTaskCallback,
    );
  }

  /// Updates the persistent notification's body text, e.g. to reflect
  /// "Receiving study..." or file counts as they come in.
  static Future<void> updateText(String text) {
    return FlutterForegroundTask.updateService(notificationTitle: 'Sudarad', notificationText: text);
  }

  /// Stops the foreground service and dismisses its notification.
  static Future<void> stop() => FlutterForegroundTask.stopService();
}
