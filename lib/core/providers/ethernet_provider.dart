import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../services/ethernet_service.dart';
import '../services/storage_service.dart';

const _kDefaultScannerIp = '192.168.42.1';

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

  void _init() {
    final savedIp = StorageService.instance.scannerIP;
    if (savedIp != null) {
      state = state.copyWith(scannerIP: savedIp);
    }
    _checkConnection();
    _pollTimer = Timer.periodic(const Duration(seconds: 5), (_) => _checkConnection());
    _eventSub = _service.events.listen(_onEvent);
  }

  void _onEvent(Map<String, dynamic> event) {
    final type = event['type'] as String?;
    if (type == 'ETHERNET_CONNECTED') {
      state = state.copyWith(isConnected: true, ip: event['ip'] as String?);
      checkScannerReachable();
    } else if (type == 'ETHERNET_DISCONNECTED') {
      state = state.copyWith(isConnected: false, scannerReachable: false);
    }
  }

  Future<void> _checkConnection() async {
    final connected = await _service.isEthernetConnected();
    final ip = connected ? await _service.getEthernetIP() : null;
    state = state.copyWith(isConnected: connected, ip: ip);
  }

  Future<void> checkScannerReachable() async {
    state = state.copyWith(checkingScanner: true);
    final reachable = await _service.pingScanner(state.scannerIP);
    state = state.copyWith(scannerReachable: reachable, checkingScanner: false);
  }

  void setScannerIP(String ip) {
    state = state.copyWith(scannerIP: ip);
    StorageService.instance.setScannerIP(ip);
    checkScannerReachable();
  }

  bool get isReadyForDicom => state.isConnected;

  @override
  void dispose() {
    _pollTimer?.cancel();
    _eventSub?.cancel();
    super.dispose();
  }
}

final ethernetProvider =
    StateNotifierProvider<EthernetNotifier, EthernetState>((ref) {
  return EthernetNotifier();
});
