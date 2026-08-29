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

  /// This device's IP address on the ethernet adapter's interface, or null
  /// if no ethernet interface is up. Cached for 10 seconds since native
  /// interface enumeration is relatively expensive and this is polled from
  /// UI; pass [forceRefresh] to bypass the cache (e.g. right after the user
  /// plugs in the adapter).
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

  /// Whether a USB-C ethernet adapter is currently plugged in and has an
  /// active link (not whether the scanner specifically is reachable — see
  /// [pingScanner] for that).
  Future<bool> isEthernetConnected() async {
    final result = await _methodChannel.invokeMethod<bool>('isEthernetConnected');
    return result ?? false;
  }

  /// ICMP-pings [host] (the scanner's IP) over the ethernet link to verify
  /// it's reachable before attempting a DICOM association. Swallows any
  /// platform exception (e.g. unsupported on this device/OS version) and
  /// reports it as a plain `false` rather than propagating, since this is
  /// used as a best-effort connectivity check in the UI.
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

  /// Raw interface details (IP, subnet mask, gateway, etc.) from the native
  /// side, shown on diagnostics/troubleshooting UI when a technician can't
  /// get the scanner connection working.
  Future<Map<String, String>> getEthernetDetails() async {
    final result = await _methodChannel.invokeMethod<Map>('getEthernetDetails');
    return Map<String, String>.from(result ?? {});
  }

  /// MAC address of the ethernet adapter, if available.
  Future<String?> getEthernetMacAddress() async {
    return _methodChannel.invokeMethod<String>('getEthernetMacAddress');
  }

  Stream<Map<String, dynamic>>? _events;

  /// Broadcast stream of raw connectivity events (adapter plugged/unplugged,
  /// link state changes) from the native side. Lazily subscribed and
  /// cached like [DicomService.events].
  Stream<Map<String, dynamic>> get events {
    _events ??= _eventChannel
        .receiveBroadcastStream()
        .map((e) => Map<String, dynamic>.from(e as Map));
    return _events!;
  }
}
