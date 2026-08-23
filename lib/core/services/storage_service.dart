import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:hive_flutter/hive_flutter.dart';
import '../models/upload_item.dart';

/// Central persistence layer: JWT tokens in secure storage, everything else
/// (upload queue, small local-only preferences) in Hive boxes.
class StorageService {
  StorageService._();
  static final StorageService instance = StorageService._();

  static const _secureStorage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );

  static const _kAccessToken = 'access_token';
  static const _kRefreshToken = 'refresh_token';

  static const uploadsBoxName = 'uploads';
  static const prefsBoxName = 'prefs';

  static const _kTechnicianMode = 'technician_mode';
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

  late Box _uploadsBox;
  late Box _prefsBox;

  Future<void> init() async {
    await Hive.initFlutter();
    _uploadsBox = await Hive.openBox(uploadsBoxName);
    _prefsBox = await Hive.openBox(prefsBoxName);
  }

  // ---- Tokens ----

  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
  }) async {
    await _secureStorage.write(key: _kAccessToken, value: accessToken);
    await _secureStorage.write(key: _kRefreshToken, value: refreshToken);
  }

  Future<String?> getAccessToken() => _secureStorage.read(key: _kAccessToken);

  Future<String?> getRefreshToken() =>
      _secureStorage.read(key: _kRefreshToken);

  Future<void> clearTokens() async {
    await _secureStorage.delete(key: _kAccessToken);
    await _secureStorage.delete(key: _kRefreshToken);
  }

  // ---- Technician mode (local-only preference, not a server role) ----

  bool get isTechnicianMode =>
      _prefsBox.get(_kTechnicianMode, defaultValue: false) as bool;

  Future<void> setTechnicianMode(bool value) =>
      _prefsBox.put(_kTechnicianMode, value);

  // ---- Ethernet scanner IP (client-side connectivity preference) ----

  String? get scannerIP => _prefsBox.get(_kScannerIp) as String?;

  Future<void> setScannerIP(String ip) => _prefsBox.put(_kScannerIp, ip);

  // ---- DICOM listener AE title — must match whatever the technician
  // programs into the scanner console as the destination AE title, so it
  // has to be user-configurable rather than a fixed constant. ----

  String? get aeTitle => _prefsBox.get(_kAeTitle) as String?;

  Future<void> setAeTitle(String value) => _prefsBox.put(_kAeTitle, value);

  // ---- Notification preferences (local-only, mirrors web's localStorage toggles) ----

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

  String get prefTheme => _prefsBox.get(_kPrefTheme, defaultValue: 'system') as String;
  Future<void> setPrefTheme(String value) => _prefsBox.put(_kPrefTheme, value);

  String get prefTimezone =>
      _prefsBox.get(_kPrefTimezone, defaultValue: 'Africa/Khartoum') as String;
  Future<void> setPrefTimezone(String value) => _prefsBox.put(_kPrefTimezone, value);

  String get prefDateFormat =>
      _prefsBox.get(_kPrefDateFormat, defaultValue: 'DD/MM/YYYY') as String;
  Future<void> setPrefDateFormat(String value) => _prefsBox.put(_kPrefDateFormat, value);

  // ---- Language preference (local-only, drives the app's Locale) ----

  String? get language => _prefsBox.get(_kPrefLanguage) as String?;

  Future<void> setLanguage(String value) => _prefsBox.put(_kPrefLanguage, value);

  // ---- Upload queue persistence ----

  List<UploadItem> getAllUploads() {
    return _uploadsBox.values
        .map((e) => UploadItem.fromMap(e as Map))
        .toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  Future<void> saveUpload(UploadItem item) =>
      _uploadsBox.put(item.id, item.toMap());

  Future<void> deleteUpload(String id) => _uploadsBox.delete(id);
}
