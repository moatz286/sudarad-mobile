import 'package:flutter_test/flutter_test.dart';
import 'package:sudarad_mobile/core/api/collaboration_api.dart';

import '../../support/fake_http_client_adapter.dart';

void main() {
  late FakeHttpClientAdapter adapter;
  late CollaborationApi api;

  setUp(() {
    adapter = installFakeAdapter();
    api = CollaborationApi();
  });

  test('studyConsultations() GETs /collaboration/consultations/study/:id', () async {
    adapter.queueJson([
      {
        'id': 'c-1',
        'studyId': 'study-1',
        'requestingRadiologist': {
          'id': 'r-1',
          'user': {'firstName': 'Local', 'lastName': 'Rad'},
        },
        'consultingRadiologist': {
          'id': 'r-2',
          'user': {'firstName': 'Local2', 'lastName': 'Rad'},
        },
        'isResolved': false,
      },
    ]);

    final result = await api.studyConsultations('study-1');

    expect(adapter.requests.single.method, 'GET');
    expect(adapter.requests.single.path, '/collaboration/consultations/study/study-1');
    expect(result, hasLength(1));
    expect(result.single.requestingRadiologist.name, 'Local Rad');
    expect(result.single.consultingRadiologist.name, 'Local2 Rad');
    expect(result.single.isResolved, isFalse);
  });

  group('ConsultationParty.fromJson', () {
    test('composes a name from user.firstName/lastName when present', () {
      final party = ConsultationParty.fromJson({
        'id': 'r-1',
        'user': {'firstName': 'Local', 'lastName': 'Rad'},
      });
      expect(party.name, 'Local Rad');
    });

    test('falls back to a bare "name" field when no user object is present', () {
      final party = ConsultationParty.fromJson({'id': 'r-1', 'name': 'Fallback Name'});
      expect(party.name, 'Fallback Name');
    });

    test('returns an empty party for null json', () {
      final party = ConsultationParty.fromJson(null);
      expect(party.id, '');
      expect(party.name, '');
    });
  });
}
