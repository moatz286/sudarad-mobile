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
