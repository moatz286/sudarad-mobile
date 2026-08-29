import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../services/ethernet_service.dart';
import '../services/storage_service.dart';

const _kDefaultScannerIp = '192.168.42.1';

/// State for [EthernetNotifier]: adapter connectivity and scanner
/// reachability over it.
class EthernetState {
  final bool isConnected;
  final String? ip;
  final String scannerIP;
  final bool scannerReachable;
  final bool checkingScanner;

  const EthernetState({
    this.isConnected = false,
    this.ip,
    this.scannerIP = _kDefaultScannerIp,
    this.scannerReachable = false,
    this.checkingScanner = false,
  });

  EthernetState copyWith({
    bool? isConnected,
    String? ip,
    String? scannerIP,
    bool? scannerReachable,
    bool? checkingScanner,
  }) {
    return EthernetState(
      isConnected: isConnected ?? this.isConnected,
      ip: ip ?? this.ip,
      scannerIP: scannerIP ?? this.scannerIP,
      scannerReachable: scannerReachable ?? this.scannerReachable,
      checkingScanner: checkingScanner ?? this.checkingScanner,
    );
  }
}


/// Tracks whether a usable DICOM-receiving transport is up - a USB-C
/// Ethernet adapter, or an active WiFi connection (e.g. tablet and sender
/// sharing the same hotspot) - plus scanner reachability. This is purely a
/// connectivity/transport concern — once DICOM bytes arrive over either
/// link, they go through the exact same DicomListenerPlugin and upload
/// pipeline as any other transport.
class EthernetNotifier extends StateNotifier<EthernetState> {
  EthernetNotifier() : super(const EthernetState()) {
    _init();
  }

  final EthernetService _service = EthernetService();
  Timer? _pollTimer;
  StreamSubscription<Map<String, dynamic>>? _eventSub;

  /// Loads the saved scanner IP, does an immediate connectivity check, then
  /// starts a 5-second poll (as a fallback/complement to [_onEvent]'s
  /// pushed native connectivity events).
  void _init() {
    final savedIp = StorageService.instance.scannerIP;
    if (savedIp != null) {
      state = state.copyWith(scannerIP: savedIp);
    }
    _checkConnection();
    _pollTimer = Timer.periodic(const Duration(seconds: 5), (_) => _checkConnection());
    _eventSub = _service.events.listen(_onEvent);
  }

  /// Reacts to a pushed native connectivity event (adapter plugged/unplugged)
  /// — re-checks scanner reachability as soon as the link comes up rather
  /// than waiting for the next poll tick.
  void _onEvent(Map<String, dynamic> event) {
    final type = event['type'] as String?;
    if (type == 'ETHERNET_CONNECTED') {
      state = state.copyWith(isConnected: true, ip: event['ip'] as String?);
      checkScannerReachable();
    } else if (type == 'ETHERNET_DISCONNECTED') {
      state = state.copyWith(isConnected: false, scannerReachable: false);
    }
  }

  /// Polled connectivity check — refreshes [EthernetState.isConnected]/[EthernetState.ip].
  Future<void> _checkConnection() async {
    final connected = await _service.isEthernetConnected();
    final ip = connected ? await _service.getEthernetIP() : null;
    state = state.copyWith(isConnected: connected, ip: ip);
  }

  /// Pings the configured scanner IP to update [EthernetState.scannerReachable].
  Future<void> checkScannerReachable() async {
    state = state.copyWith(checkingScanner: true);
    final reachable = await _service.pingScanner(state.scannerIP);
    state = state.copyWith(scannerReachable: reachable, checkingScanner: false);
  }

  /// Updates and persists the scanner IP the technician configured, then
  /// immediately re-checks reachability against the new address.
  void setScannerIP(String ip) {
    state = state.copyWith(scannerIP: ip);
    StorageService.instance.setScannerIP(ip);
    checkScannerReachable();
  }

  /// Whether *some* usable transport is up — currently just mirrors
  /// [EthernetState.isConnected] (WiFi-based readiness isn't tracked by
  /// this notifier since it doesn't need a native connectivity check).
  bool get isReadyForDicom => state.isConnected;

  @override
  void dispose() {
    _pollTimer?.cancel();
    _eventSub?.cancel();
    super.dispose();
  }
}

/// Drives the ethernet/scanner-connectivity UI on the technician direct
/// receive screen.
final ethernetProvider =
    StateNotifierProvider<EthernetNotifier, EthernetState>((ref) {
  return EthernetNotifier();
});
