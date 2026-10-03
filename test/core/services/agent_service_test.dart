import 'package:flutter_test/flutter_test.dart';
import 'package:sudarad_mobile/core/services/agent_service.dart';

DiscoveredAgent _agent(String name, String host, [int port = 8081]) =>
    DiscoveredAgent(name: name, host: host, port: port);

void main() {
  group('AgentService.dedupe', () {
    test('collapses the same agent announced several times (once per network interface)', () {
      final found = [
        _agent('sudarad-agent-latest._sudarad._tcp.local', '192.168.8.106'),
        _agent('sudarad-agent-latest._sudarad._tcp.local', '192.168.8.106'),
        _agent('sudarad-agent-latest._sudarad._tcp.local', '192.168.8.106'),
        _agent('sudarad-agent-latest._sudarad._tcp.local', '192.168.8.106'),
      ];

      expect(AgentService.dedupe(found), hasLength(1));
    });

    test('keeps genuinely different agents: other name, other address or other port', () {
      final found = [
        _agent('agent-a._sudarad._tcp.local', '192.168.8.106'),
        _agent('agent-b._sudarad._tcp.local', '192.168.8.106'),
        _agent('agent-a._sudarad._tcp.local', '192.168.8.107'),
        _agent('agent-a._sudarad._tcp.local', '192.168.8.106', 9000),
      ];

      expect(AgentService.dedupe(found), hasLength(4));
    });

    test('keeps the first occurrence and the original order', () {
      final first = _agent('a._sudarad._tcp.local', '10.0.0.1');
      final second = _agent('b._sudarad._tcp.local', '10.0.0.2');

      final result = AgentService.dedupe([first, second, _agent('a._sudarad._tcp.local', '10.0.0.1')]);

      expect(result, [first, second]);
    });
  });

  group('AgentStatus.fromJson', () {
    test('reads version, pending and the held-studies count', () {
      final s = AgentStatus.fromJson({'version': '1.1.0', 'pending': 3, 'unlinked': 1});

      expect(s.version, '1.1.0');
      expect(s.pending, 3);
      expect(s.unlinked, 1);
    });

    test('an older agent without "unlinked" reads as none waiting', () {
      final s = AgentStatus.fromJson({'version': '1.0.0', 'pending': 2});

      expect(s.unlinked, 0);
    });
  });
}
