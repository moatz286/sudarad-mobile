import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import '../api/support_api.dart';
import '../services/agent_service.dart';

/// Reports a locally-discovered scanner agent's health to the backend every
/// 5 minutes, foreground-only (matches [NotificationNotifier]'s existing
/// Timer.periodic pattern — no `workmanager` dependency added since true
/// background/app-killed reporting isn't required and the real source of
/// truth is the agent's own direct HealthReporter, per sudarad-agent).
///
/// Only fires when [start] has been called (gated externally on the current
/// user being MEDICAL_CENTER_ADMIN — `technicianMode` itself is not a gate,
/// just client display state) AND a local agent is discovered on this tick.
/// Never throws into the app on failure.
class AgentHealthPingService {
  AgentHealthPingService._();
  static final AgentHealthPingService instance = AgentHealthPingService._();

  final _agentService = AgentService();
  final _supportApi = SupportApi();
  Timer? _timer;
  String? _centerId;

  bool get isRunning => _timer != null;

  void start(String centerId) {
    if (_timer != null && _centerId == centerId) return;
    stop();
    _centerId = centerId;
    _tick();
    _timer = Timer.periodic(const Duration(minutes: 5), (_) => _tick());
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
    _centerId = null;
  }

  Future<void> _tick() async {
    final centerId = _centerId;
    if (centerId == null) return;

    try {
      final agents = await _agentService.discover(timeout: const Duration(seconds: 4));
      if (agents.isEmpty) return;
      final agent = agents.first;

      final dio = Dio(BaseOptions(
        baseUrl: agent.baseUrl,
        connectTimeout: const Duration(seconds: 5),
        receiveTimeout: const Duration(seconds: 5),
      ));
      final response = await dio.get('/status');
      final status = response.data as Map<String, dynamic>;

      await _supportApi.agentHealthPing(
        centerId: centerId,
        agentVersion: status['agentVersion'] as String? ?? status['version'] as String? ?? 'unknown',
        methods: (status['methods'] as Map<String, dynamic>?) ?? const {},
        queue: (status['queue'] as Map<String, dynamic>?) ?? const {},
        unlinked: status['unlinked'] as int? ?? 0,
        lastUploadAt: status['lastUploadAt'] != null ? DateTime.tryParse(status['lastUploadAt'] as String) : null,
      );
    } catch (e) {
      debugPrint('AgentHealthPingService: tick failed (non-fatal): $e');
    }
  }
}
