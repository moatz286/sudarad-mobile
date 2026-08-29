import 'package:permission_handler/permission_handler.dart';

/// Thin wrapper over permission_handler for the handful of runtime
/// permissions this app needs (Android 6+ requires requesting these at the
/// point of use, not just declaring them in the manifest).
class PermissionService {
  /// Requests camera permission if not already granted (used before opening
  /// the OCR document-scan capture flow).
  static Future<bool> ensureCamera() async {
    final status = await Permission.camera.status;
    if (status.isGranted) return true;
    final result = await Permission.camera.request();
    return result.isGranted;
  }

  /// Checks current status only — never triggers a permission request or a
  /// redirect to Settings. Callers use this to distinguish "already
  /// granted" from "about to redirect to Settings" before calling
  /// [ensureStorage].
  static Future<bool> isStorageGranted() async {
    if (await Permission.manageExternalStorage.isGranted) return true;
    return (await Permission.storage.status).isGranted;
  }

  /// USB import needs to read arbitrary files under /storage/*. On Android
  /// 11+ that requires the "All files access" special permission rather
  /// than the regular storage permission.
  static Future<bool> ensureStorage() async {
    if (await Permission.manageExternalStorage.isGranted) return true;
    final manageResult = await Permission.manageExternalStorage.request();
    if (manageResult.isGranted) return true;

    // Fall back to the legacy permission for older Android versions where
    // MANAGE_EXTERNAL_STORAGE isn't applicable.
    final storageResult = await Permission.storage.request();
    return storageResult.isGranted;
  }

  /// Requests the POST_NOTIFICATIONS runtime permission (Android 13+; a
  /// no-op grant on older versions where it's not required).
  static Future<bool> ensureNotifications() async {
    final status = await Permission.notification.status;
    if (status.isGranted) return true;
    final result = await Permission.notification.request();
    return result.isGranted;
  }
}
