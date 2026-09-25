import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:in_app_update/in_app_update.dart';

/// Result of a [AppUpdateService.checkAndUpdate] call, for callers (the
/// manual "Check for Updates" button) that want to show the user something;
/// the silent auto-check on launch/resume ignores this and just lets a
/// flexible update download in the background.
enum AppUpdateCheckResult {
  /// Not running on Android — Play's In-App Update API (what this service
  /// wraps) has no equivalent on iOS/desktop.
  unsupported,

  /// Already on the latest version.
  upToDate,

  /// An update started downloading in the background (flexible) or Play's
  /// full-screen update flow was shown (immediate).
  updating,

  /// A previously-started flexible update finished downloading and is
  /// ready to install — [AppUpdateService.completeFlexibleUpdate] should be
  /// offered.
  readyToInstall,

  /// The check itself failed (no Play Store on this device/build, no
  /// network, etc.) — silently ignorable for the auto-check, worth
  /// surfacing for a manual one.
  failed,
}

/// Thin wrapper around the `in_app_update` plugin (Google Play's In-App
/// Update API). Only ever does anything on a build actually installed
/// through Google Play — Play Core's `checkForUpdate()` itself is a no-op
/// (returns `updateNotAvailable`) for a sideloaded/adb-installed APK, since
/// there's no Play-managed install session to check against. See
/// `docs/app-links.md`'s sibling note in the Play Store deploy workflow for
/// how a build actually reaches a device this can act on.
///
/// Defaults to a flexible update (download in the background, prompt to
/// restart once ready) rather than Play's immediate/blocking flow — this is
/// a professional tool people are mid-task in, not a consumer app where a
/// forced full-screen update is acceptable. [checkAndUpdate] falls back to
/// immediate only if Play reports flexible isn't allowed for this update
/// (e.g. it's marked high-priority) but immediate is.
class AppUpdateService {
  AppUpdateService._();
  static final AppUpdateService instance = AppUpdateService._();

  bool _flexibleUpdateInFlight = false;

  Future<AppUpdateCheckResult> checkAndUpdate() async {
    if (!Platform.isAndroid) return AppUpdateCheckResult.unsupported;
    try {
      final info = await InAppUpdate.checkForUpdate();
      if (info.installStatus == InstallStatus.downloaded) {
        return AppUpdateCheckResult.readyToInstall;
      }
      if (info.updateAvailability != UpdateAvailability.updateAvailable) {
        return AppUpdateCheckResult.upToDate;
      }
      if (info.flexibleUpdateAllowed) {
        // startFlexibleUpdate() itself shows Play's own confirmation
        // dialog and, once accepted, downloads in the background — the
        // returned future completes when the download finishes (or
        // throws if the user declines/it fails), not when the user
        // accepts. Guarded against overlapping calls (e.g. the launch
        // check and a manual tap racing) since Play Core doesn't like a
        // second flexible-update session starting mid-download.
        if (_flexibleUpdateInFlight) return AppUpdateCheckResult.updating;
        _flexibleUpdateInFlight = true;
        try {
          final result = await InAppUpdate.startFlexibleUpdate();
          if (result != AppUpdateResult.success) {
            return AppUpdateCheckResult.failed;
          }
        } finally {
          _flexibleUpdateInFlight = false;
        }
        return AppUpdateCheckResult.readyToInstall;
      }
      if (info.immediateUpdateAllowed) {
        final result = await InAppUpdate.performImmediateUpdate();
        return result == AppUpdateResult.success ? AppUpdateCheckResult.upToDate : AppUpdateCheckResult.failed;
      }
      // Update exists but Play won't let either flow run right now (rare —
      // e.g. a precondition like "must be on wifi" isn't met).
      return AppUpdateCheckResult.failed;
    } catch (e) {
      debugPrint('AppUpdateService.checkAndUpdate failed: $e');
      return AppUpdateCheckResult.failed;
    }
  }

  /// Silent variant for the launch/resume auto-check: starts a flexible
  /// download in the background if one's available, but never surfaces an
  /// immediate/blocking update flow (that always needs to be a deliberate,
  /// visible action, not something that ambushes the user mid-session) and
  /// swallows every error — a failed background check has nothing useful
  /// to tell the user and the manual button in About covers the same
  /// ground with real feedback if they go looking.
  Future<void> silentCheck() async {
    if (!Platform.isAndroid) return;
    try {
      final info = await InAppUpdate.checkForUpdate();
      if (info.updateAvailability == UpdateAvailability.updateAvailable &&
          info.flexibleUpdateAllowed &&
          !_flexibleUpdateInFlight) {
        _flexibleUpdateInFlight = true;
        try {
          await InAppUpdate.startFlexibleUpdate();
        } finally {
          _flexibleUpdateInFlight = false;
        }
      }
    } catch (e) {
      debugPrint('AppUpdateService.silentCheck failed: $e');
    }
  }

  /// Checks whether a flexible update finished downloading while the app
  /// was backgrounded, without starting a new one — call on resume.
  Future<bool> hasUpdateReadyToInstall() async {
    if (!Platform.isAndroid) return false;
    try {
      final info = await InAppUpdate.checkForUpdate();
      return info.installStatus == InstallStatus.downloaded;
    } catch (e) {
      debugPrint('AppUpdateService.hasUpdateReadyToInstall failed: $e');
      return false;
    }
  }

  /// Installs a flexible update that's finished downloading (prompts the
  /// user via Play's own UI) — call once [checkAndUpdate] or
  /// [hasUpdateReadyToInstall] reports it's ready.
  Future<void> completeFlexibleUpdate() => InAppUpdate.completeFlexibleUpdate();
}
