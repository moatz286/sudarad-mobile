import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../services/agent_service.dart';

/// State for [AgentDiscoveryNotifier]: the discovered agents and their
/// last-known statuses.
class AgentDiscoveryState {
  final bool scanning;
  final List<DiscoveredAgent> agents;
  final Map<String, AgentStatus> statuses;
  final String? error;

  const AgentDiscoveryState({
    this.scanning = false,
    this.agents = const [],
    this.statuses = const {},
    this.error,
  });

  AgentDiscoveryState copyWith({
    bool? scanning,
    List<DiscoveredAgent>? agents,
    Map<String, AgentStatus>? statuses,
    String? error,
  }) {
    return AgentDiscoveryState(
      scanning: scanning ?? this.scanning,
      agents: agents ?? this.agents,
      statuses: statuses ?? this.statuses,
      error: error,
    );
  }
}

/// Discovers Sudarad Pi/PC agents via mDNS and polls their `/status` every
/// 5 seconds while the AgentDiscoveryScreen is active. The real agent is
/// autonomous (it uploads with its own token), so this provider only
/// surfaces discovery + status, plus the ability to push a local file to it.
class AgentDiscoveryNotifier extends StateNotifier<AgentDiscoveryState> {
  AgentDiscoveryNotifier() : super(const AgentDiscoveryState());

  final AgentService _service = AgentService();
  Timer? _pollTimer;

  /// Runs one mDNS discovery pass, then starts polling every discovered
  /// agent's status every 5 seconds until [dispose].
  Future<void> scan() async {
    state = state.copyWith(scanning: true, error: null);
    try {
      final agents = await _service.discover();
      state = state.copyWith(scanning: false, agents: agents);
      _startPolling();
    } catch (e) {
      state = state.copyWith(scanning: false, error: 'Discovery failed: $e');
    }
  }

  void _startPolling() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(seconds: 5), (_) => _pollStatuses());
    _pollStatuses();
  }

  Future<void> _pollStatuses() async {
    final updated = <String, AgentStatus>{};
    for (final agent in state.agents) {
      try {
        updated[agent.name] = await _service.getStatus(agent);
      } catch (_) {
        // Agent unreachable this cycle — keep previous status if any.
        final prev = state.statuses[agent.name];
        if (prev != null) updated[agent.name] = prev;
      }
    }
    state = state.copyWith(statuses: updated);
  }

  /// Hands a locally-held file off to [agent] for it to take over
  /// upload/matching.
  Future<void> pushFile(DiscoveredAgent agent, String filePath, {String? studyUid}) {
    return _service.pushFile(agent, filePath, studyUid: studyUid);
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }
}

/// Drives [AgentDiscoveryScreen]'s scan/status UI.
final agentDiscoveryProvider =
    StateNotifierProvider<AgentDiscoveryNotifier, AgentDiscoveryState>((ref) {
  return AgentDiscoveryNotifier();
});
