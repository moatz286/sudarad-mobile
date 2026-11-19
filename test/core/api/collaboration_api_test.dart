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

  test('getById() parses the party user ids and the masked study summary', () async {
    adapter.queueJson({
      'id': 'c-1',
      'studyId': 'study-1',
      'message': 'Is this a meningioma?',
      'isResolved': false,
      'requestingRadiologist': {
        'id': 'r-1',
        'user': {'id': 'u-1', 'firstName': 'Sara', 'lastName': 'Osman'},
      },
      'consultingRadiologist': {
        'id': 'r-2',
        'user': {'id': 'u-2', 'firstName': 'Omar', 'lastName': 'Hassan'},
      },
      'study': {
        'id': 'study-1',
        'modality': 'MRI',
        'description': 'Brain with contrast',
        'center': {'id': 'center-1', 'name': 'Nile Imaging'},
      },
    });

    final c = await api.getById('c-1');

    expect(adapter.requests.single.path, '/collaboration/consultations/c-1');
    expect(c.consultingRadiologist.userId, 'u-2');
    expect(c.requestingRadiologist.userId, 'u-1');
    expect(c.studyModality, 'MRI');
    expect(c.studyDescription, 'Brain with contrast');
    expect(c.centerName, 'Nile Imaging');
  });

  test('sendMessageRest() returns the updated consultation the backend answers with', () async {
    adapter.queueJson({
      'id': 'c-1',
      'studyId': 'study-1',
      'isResolved': false,
      'chatMessages': [
        {'text': 'hello', 'sentAt': '2026-11-17T10:00:00.000Z', 'radiologistId': 'r-1', 'userId': 'u-1'},
      ],
    });

    final c = await api.sendMessageRest('c-1', 'hello');

    expect(adapter.requests.single.method, 'POST');
    expect(adapter.requests.single.path, '/collaboration/consultations/c-1/messages');
    expect(c.id, 'c-1');
    expect(c.chatMessages.single.text, 'hello');
    expect(c.chatMessages.single.radiologistId, 'r-1');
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

    test('keeps the account id from user.id', () {
      final party = ConsultationParty.fromJson({
        'id': 'r-1',
        'user': {'id': 'u-1', 'firstName': 'A', 'lastName': 'B'},
      });
      expect(party.userId, 'u-1');
    });

    test('returns an empty party for null json', () {
      final party = ConsultationParty.fromJson(null);
      expect(party.id, '');
      expect(party.name, '');
    });
  });
}
