import 'package:flutter/services.dart';

/// Wraps the native `EthernetPlugin` (Kotlin) — detects a USB-C-to-Ethernet
/// adapter's network interface, reports connectivity, and pings the scanner.
/// This is purely an alternate physical transport for the same DIMSE traffic
/// the DicomListenerPlugin already handles; it does not change the upload
/// pipeline or backend contract at all.
class EthernetService {
  static const _methodChannel = MethodChannel('io.sudarad/ethernet');
  static const _eventChannel = EventChannel('io.sudarad/ethernet_events');

  String? _cachedIp;
  DateTime? _cachedAt;

  Future<String?> getEthernetIP({bool forceRefresh = false}) async {
    if (!forceRefresh &&
        _cachedIp != null &&
        _cachedAt != null &&
        DateTime.now().difference(_cachedAt!) < const Duration(seconds: 10)) {
      return _cachedIp;
    }
    final ip = await _methodChannel.invokeMethod<String>('getEthernetIP');
    _cachedIp = ip;
    _cachedAt = DateTime.now();
    return ip;
  }

  Future<bool> isEthernetConnected() async {
    final result = await _methodChannel.invokeMethod<bool>('isEthernetConnected');
    return result ?? false;
  }

  Future<bool> pingScanner(String host, {int timeoutMs = 2000}) async {
    try {
      final result = await _methodChannel.invokeMethod<bool>('pingScanner', {
        'host': host,
        'timeout': timeoutMs,
      });
      return result ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<Map<String, String>> getEthernetDetails() async {
    final result = await _methodChannel.invokeMethod<Map>('getEthernetDetails');
    return Map<String, String>.from(result ?? {});
  }

  Future<String?> getEthernetMacAddress() async {
    return _methodChannel.invokeMethod<String>('getEthernetMacAddress');
  }

  Stream<Map<String, dynamic>>? _events;

  Stream<Map<String, dynamic>> get events {
    _events ??= _eventChannel
        .receiveBroadcastStream()
        .map((e) => Map<String, dynamic>.from(e as Map));
    return _events!;
  }
}
