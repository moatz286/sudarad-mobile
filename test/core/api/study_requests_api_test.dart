import 'package:flutter_test/flutter_test.dart';
import 'package:sudarad_mobile/core/api/study_requests_api.dart';
import 'package:sudarad_mobile/core/models/study_request.dart';

import '../../support/fake_http_client_adapter.dart';

void main() {
  late FakeHttpClientAdapter adapter;
  late StudyRequestsApi api;

  setUp(() {
    adapter = installFakeAdapter();
    api = StudyRequestsApi();
  });

  group('qrLookup', () {
    test('POSTs the scanned code and maps the response into QrLookupResult', () async {
      adapter.queueJson({
        'patientId': '12345678901',
        'patientName': 'Test Patient',
        'patientIdType': 'GUARDIAN_ID',
        'guardianRelationship': 'father',
        'patientAge': 8,
        'patientGender': 'male',
      });

      final result = await api.qrLookup('some-code');

      final req = adapter.requests.single;
      expect(req.method, 'POST');
      expect(req.path, '/study-requests/qr-lookup');
      expect((req.data as Map)['code'], 'some-code');

      expect(result.patientId, '12345678901');
      expect(result.patientName, 'Test Patient');
      expect(result.patientIdType, PatientIdType.guardianId);
      expect(result.guardianRelationship, 'father');
      expect(result.patientAge, 8);
      expect(result.patientGender, 'male');
    });

    test('defaults patientIdType to nationalId and leaves optional fields null when absent', () async {
      adapter.queueJson({
        'patientId': '12345678901',
        'patientName': 'Test Patient',
      });

      final result = await api.qrLookup('some-code');

      expect(result.patientIdType, PatientIdType.nationalId);
      expect(result.guardianRelationship, isNull);
      expect(result.patientAge, isNull);
      expect(result.patientGender, isNull);
    });
  });
}
