import 'package:local_auth/local_auth.dart';

/// Thin wrapper around `local_auth`. `authenticate()` allows device-credential
/// fallback (PIN/pattern/passcode), not biometric-only — a staff member with
/// no fingerprint/face enrolled but a device lock screen shouldn't be locked
/// out of their own app.
class BiometricAuthService {
  BiometricAuthService._();
  static final BiometricAuthService instance = BiometricAuthService._();

  final _auth = LocalAuthentication();

  Future<bool> isSupported() async {
    try {
      return await _auth.isDeviceSupported();
    } catch (_) {
      return false;
    }
  }

  Future<bool> authenticate({
    String reason = 'Verify your identity to continue',
  }) async {
    try {
      return await _auth.authenticate(
        localizedReason: reason,
        persistAcrossBackgrounding: true,
      );
    } catch (_) {
      return false;
    }
  }
}
