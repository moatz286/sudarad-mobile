import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:hive_ce_flutter/hive_ce_flutter.dart';
import '../models/upload_item.dart';

/// Central persistence layer: JWT tokens in secure storage, everything else
/// (upload queue, small local-only preferences) in Hive boxes.
class StorageService {
  StorageService._();
  static final StorageService instance = StorageService._();

  // v11's default AndroidOptions() is unconditionally AES-GCM + RSA-OAEP
  // KeyStore-backed encryption (stronger than the old encryptedSharedPreferences
  // toggle this replaces, which is gone since that's now always-on baseline
  // behavior). migrateOnAlgorithmChange defaults to true, so existing tokens
  // stored under the old scheme are transparently migrated on first read.
  static const _secureStorage = FlutterSecureStorage(
    aOptions: AndroidOptions(),
  );

  static const _kAccessToken = 'access_token';
  static const _kRefreshToken = 'refresh_token';
  static const _kBiometricEmail = 'biometric_signin_email';
  static const _kBiometricPassword = 'biometric_signin_password';

  static const uploadsBoxName = 'uploads';
  static const prefsBoxName = 'prefs';

  static const _kTechnicianMode = 'technician_mode';
  static const _kBiometricLoginEnabled = 'biometric_login_enabled';
  static const _kScannerIp = 'ethernet_scanner_ip';
  static const _kAeTitle = 'dicom_ae_title';

  static const _kNotifyNewStudies = 'notify_new_studies';
  static const _kNotifyReportReady = 'notify_report_ready';
  static const _kNotifyPricingUpdates = 'notify_pricing_updates';
  static const _kNotifyEmailSummary = 'notify_email_summary';

  static const _kPrefTheme = 'pref_theme';
  static const _kPrefTimezone = 'pref_timezone';
  static const _kPrefDateFormat = 'pref_date_format';
  static const _kPrefLanguage = 'pref_language';
  static const _kSavedEmail = 'saved_login_email';

  late Box _uploadsBox;
  late Box _prefsBox;

  /// Opens the Hive boxes this service reads/writes. Must be awaited once
  /// at app startup (before any other member is used) since the `late`
  /// box fields are otherwise uninitialized.
  Future<void> init() async {
    await Hive.initFlutter();
    _uploadsBox = await Hive.openBox(uploadsBoxName);
    _prefsBox = await Hive.openBox(prefsBoxName);
  }

  // ---- Tokens ----

  /// Persists the JWT access/refresh token pair in encrypted secure storage
  /// (Android EncryptedSharedPreferences), called after a successful
  /// login or token refresh.
  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
  }) async {
    await _secureStorage.write(key: _kAccessToken, value: accessToken);
    await _secureStorage.write(key: _kRefreshToken, value: refreshToken);
  }

  /// The current JWT access token, or null if the user isn't logged in.
  Future<String?> getAccessToken() => _secureStorage.read(key: _kAccessToken);

  /// The current JWT refresh token, used by [DioClient] to silently obtain
  /// a new access token when a request comes back 401.
  Future<String?> getRefreshToken() =>
      _secureStorage.read(key: _kRefreshToken);

  /// Wipes both tokens from secure storage, effectively logging the user
  /// out on this device.
  Future<void> clearTokens() async {
    await _secureStorage.delete(key: _kAccessToken);
    await _secureStorage.delete(key: _kRefreshToken);
  }

  // ---- Fingerprint sign-in credentials ----
  //
  // Unlike the app lock below (which only guards a still-valid session),
  // fingerprint sign-in has to work after logout or session expiry, when
  // there's no token left to reuse — so it keeps the account's email and
  // password here, in the same Keystore-encrypted storage as the tokens,
  // released only after a successful local_auth prompt. Deliberately NOT
  // cleared by [clearTokens]/logout: surviving logout is the whole point.

  Future<void> saveBiometricCredentials(String email, String password) async {
    await _secureStorage.write(key: _kBiometricEmail, value: email);
    await _secureStorage.write(key: _kBiometricPassword, value: password);
  }

  /// Email of the account fingerprint sign-in is set up for, or null if it
  /// isn't set up on this device.
  Future<String?> getBiometricEmail() => _secureStorage.read(key: _kBiometricEmail);

  Future<({String email, String password})?> getBiometricCredentials() async {
    final email = await _secureStorage.read(key: _kBiometricEmail);
    final password = await _secureStorage.read(key: _kBiometricPassword);
    if (email == null || password == null) return null;
    return (email: email, password: password);
  }

  Future<void> clearBiometricCredentials() async {
    await _secureStorage.delete(key: _kBiometricEmail);
    await _secureStorage.delete(key: _kBiometricPassword);
  }

  // ---- Technician mode (local-only preference, not a server role) ----

  /// Whether this device is currently in "technician mode" — a local UI
  /// toggle (not a server-side role) that switches a center-admin account
  /// into the DICOM-receive/upload workflow screens.
  bool get isTechnicianMode =>
      _prefsBox.get(_kTechnicianMode, defaultValue: false) as bool;

  Future<void> setTechnicianMode(bool value) =>
      _prefsBox.put(_kTechnicianMode, value);

  // ---- Biometric app lock (default OFF — must be turned on from Settings) ----

  bool get biometricLoginEnabled =>
      _prefsBox.get(_kBiometricLoginEnabled, defaultValue: false) as bool;

  Future<void> setBiometricLoginEnabled(bool value) =>
      _prefsBox.put(_kBiometricLoginEnabled, value);

  // ---- Ethernet scanner IP (client-side connectivity preference) ----

  /// Last-known IP address of the scanner reachable over the USB-C ethernet
  /// adapter, remembered so the technician doesn't have to re-enter it.
  String? get scannerIP => _prefsBox.get(_kScannerIp) as String?;

  Future<void> setScannerIP(String ip) => _prefsBox.put(_kScannerIp, ip);

  // ---- DICOM listener AE title — must match whatever the technician
  // programs into the scanner console as the destination AE title, so it
  // has to be user-configurable rather than a fixed constant. ----

  String? get aeTitle => _prefsBox.get(_kAeTitle) as String?;

  Future<void> setAeTitle(String value) => _prefsBox.put(_kAeTitle, value);

  // ---- Notification preferences (local-only, mirrors web's localStorage toggles) ----

  /// Whether push/local notifications should fire for newly-assigned studies.
  bool get notifyNewStudies =>
      _prefsBox.get(_kNotifyNewStudies, defaultValue: true) as bool;
  Future<void> setNotifyNewStudies(bool value) =>
      _prefsBox.put(_kNotifyNewStudies, value);

  bool get notifyReportReady =>
      _prefsBox.get(_kNotifyReportReady, defaultValue: true) as bool;
  Future<void> setNotifyReportReady(bool value) =>
      _prefsBox.put(_kNotifyReportReady, value);

  bool get notifyPricingUpdates =>
      _prefsBox.get(_kNotifyPricingUpdates, defaultValue: true) as bool;
  Future<void> setNotifyPricingUpdates(bool value) =>
      _prefsBox.put(_kNotifyPricingUpdates, value);

  bool get notifyEmailSummary =>
      _prefsBox.get(_kNotifyEmailSummary, defaultValue: false) as bool;
  Future<void> setNotifyEmailSummary(bool value) =>
      _prefsBox.put(_kNotifyEmailSummary, value);

  // ---- Display preferences (local-only, mirrors web's localStorage settings) ----

  /// Theme preference: `'system'`, `'light'`, or `'dark'`.
  String get prefTheme => _prefsBox.get(_kPrefTheme, defaultValue: 'system') as String;
  Future<void> setPrefTheme(String value) => _prefsBox.put(_kPrefTheme, value);

  /// IANA timezone used to render dates/times, e.g. `'Africa/Khartoum'`.
  String get prefTimezone =>
      _prefsBox.get(_kPrefTimezone, defaultValue: 'Africa/Khartoum') as String;
  Future<void> setPrefTimezone(String value) => _prefsBox.put(_kPrefTimezone, value);

  String get prefDateFormat =>
      _prefsBox.get(_kPrefDateFormat, defaultValue: 'DD/MM/YYYY') as String;
  Future<void> setPrefDateFormat(String value) => _prefsBox.put(_kPrefDateFormat, value);

  // ---- Language preference (local-only, drives the app's Locale) ----

  /// ISO language code (e.g. `'en'`, `'ar'`) the app's [Locale] is derived
  /// from; null means "follow system".
  String? get language => _prefsBox.get(_kPrefLanguage) as String?;

  Future<void> setLanguage(String value) => _prefsBox.put(_kPrefLanguage, value);

  // ---- Remembered login email (local-only convenience, not a credential) ----

  /// Email of the last account that logged in successfully on this device,
  /// so the login screen can prefill it and the user only has to type their
  /// password next time. Null until a first successful login.
  String? get savedEmail => _prefsBox.get(_kSavedEmail) as String?;

  Future<void> setSavedEmail(String value) => _prefsBox.put(_kSavedEmail, value);

  // ---- Upload queue persistence ----

  /// All persisted [UploadItem]s (queued/in-progress/failed/completed DICOM
  /// uploads), newest first. Backing the upload tray/queue so it survives
  /// app restarts.
  List<UploadItem> getAllUploads() {
    return _uploadsBox.values
        .map((e) => UploadItem.fromMap(e as Map))
        .toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  /// Inserts or updates an upload's persisted record, keyed by [UploadItem.id].
  Future<void> saveUpload(UploadItem item) =>
      _uploadsBox.put(item.id, item.toMap());

  /// Removes an upload record, e.g. once it's been dismissed from the tray.
  Future<void> deleteUpload(String id) => _uploadsBox.delete(id);

  /// Wipes every persisted upload record. Called on login/logout — the
  /// queue isn't scoped per-account, so without this a second account
  /// signing in on the same device would see (and could even retry, against
  /// their own studies/center) the previous account's queued uploads.
  Future<void> clearAllUploads() => _uploadsBox.clear();
}
