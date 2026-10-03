import 'package:dio/dio.dart';
import 'package:multicast_dns/multicast_dns.dart';

/// A Sudarad Pi/PC agent found via mDNS on the local network.
class DiscoveredAgent {
  final String name;
  final String host;
  final int port;

  DiscoveredAgent({required this.name, required this.host, required this.port});

  String get baseUrl => 'http://$host:$port';

  /// One agent, however many records announced it.
  String get key => '$name|$host|$port';
}

/// Snapshot of an agent's own `GET /status` response.
class AgentStatus {
  final String version;

  /// Number of files the agent has queued but not yet uploaded.
  final int pending;

  /// Studies the agent has received but is holding because no pending study
  /// request matches them yet (plus any older uploaded-but-unlinked ones).
  final int unlinked;

  AgentStatus({required this.version, required this.pending, this.unlinked = 0});

  factory AgentStatus.fromJson(Map<String, dynamic> json) => AgentStatus(
        version: json['version'] as String? ?? 'unknown',
        pending: (json['pending'] as num?)?.toInt() ?? 0,
        unlinked: (json['unlinked'] as num?)?.toInt() ?? 0,
      );
}

/// Client for the real Sudarad Pi/PC agent local REST API
/// (sudarad-agent/methods/local_api.py). The agent is a fully autonomous
/// uploader: it receives DICOM (via its own listener or a pushed /upload
/// call), queues, uploads to the backend with its own long-lived token, and
/// tries to match/link study requests itself. The mobile app's role here is
/// limited to what the agent's local API actually exposes:
///   - discover it via mDNS (`_sudarad._tcp.local.`)
///   - show its status (GET /status -> {version, pending})
///   - optionally push a locally-held file to it for it to take over
///     (POST /upload, multipart 'file' + optional 'studyUid')
/// There is no GET /studies list/download API on the real agent.
class AgentService {
  static const String serviceType = '_sudarad._tcp';

  /// Drops repeats of the same agent, keeping the first: an agent reachable
  /// on several network interfaces is announced once per interface, and the
  /// browse keeps listening, so the same record arrives many times.
  static List<DiscoveredAgent> dedupe(Iterable<DiscoveredAgent> agents) {
    final seen = <String>{};
    return [
      for (final agent in agents)
        if (seen.add(agent.key)) agent,
    ];
  }

  /// Browses mDNS for `_sudarad._tcp.local.` and resolves every advertised
  /// instance to a host/port via the standard PTR -> SRV -> A record chain.
  /// Each lookup stage has its own short timeout so one slow/absent record
  /// type doesn't stall discovery of agents that did answer; the overall
  /// [timeout] bounds the PTR browse itself. Always stops the mDNS client
  /// in a `finally`, even if a lookup throws.
  Future<List<DiscoveredAgent>> discover({
    Duration timeout = const Duration(seconds: 5),
  }) async {
    final client = MDnsClient();
    final results = <DiscoveredAgent>[];
    final seenInstances = <String>{};
    try {
      await client.start();
      await for (final ptr in client
          .lookup<PtrResourceRecord>(
            ResourceRecordQuery.serverPointer(serviceType),
          )
          .timeout(timeout, onTimeout: (sink) => sink.close())) {
        // The same instance is announced again for every interface and every
        // re-announcement; resolve it only once.
        if (!seenInstances.add(ptr.domainName)) continue;
        await for (final srv in client
            .lookup<SrvResourceRecord>(
              ResourceRecordQuery.service(ptr.domainName),
            )
            .timeout(const Duration(seconds: 2), onTimeout: (sink) => sink.close())) {
          await for (final ip in client
              .lookup<IPAddressResourceRecord>(
                ResourceRecordQuery.addressIPv4(srv.target),
              )
              .timeout(const Duration(seconds: 2), onTimeout: (sink) => sink.close())) {
            results.add(DiscoveredAgent(
              name: ptr.domainName,
              host: ip.address.address,
              port: srv.port,
            ));
          }
        }
      }
    } finally {
      client.stop();
    }
    return dedupe(results);
  }

  /// Fetches [agent]'s current status directly (bypassing the backend).
  Future<AgentStatus> getStatus(DiscoveredAgent agent) async {
    final dio = Dio(BaseOptions(
      baseUrl: agent.baseUrl,
      connectTimeout: const Duration(seconds: 5),
      receiveTimeout: const Duration(seconds: 5),
    ));
    final response = await dio.get('/status');
    return AgentStatus.fromJson(response.data as Map<String, dynamic>);
  }

  /// Hands a locally-held DICOM file off to the agent so it can take over
  /// dedup/upload/matching using its own credentials.
  Future<void> pushFile(
    DiscoveredAgent agent,
    String filePath, {
    String? studyUid,
  }) async {
    final dio = Dio(BaseOptions(
      baseUrl: agent.baseUrl,
      connectTimeout: const Duration(seconds: 5),
      sendTimeout: const Duration(seconds: 60),
    ));
    final formData = FormData.fromMap({
      'file': await MultipartFile.fromFile(filePath),
      if (studyUid != null) 'studyUid': studyUid,
    });
    await dio.post('/upload', data: formData);
  }
}
