import 'dart:io';

import 'package:dio/dio.dart';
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

  group('receipt', () {
    late File receipt;

    setUp(() async {
      final dir = await Directory.systemTemp.createTemp('receipt_test');
      receipt = File('${dir.path}/receipt.jpg')..writeAsBytesSync([1, 2, 3]);
    });

    test('scanReceipt POSTs the image as multipart "receipt" and maps the scan', () async {
      adapter.queueJson({
        'dates': ['2026-10-02'],
        'todayMatch': '2026-10-02',
        'amountCandidates': [350000, 250000.5],
        'suggestedAmount': 350000,
      });

      final scan = await api.scanReceipt(receipt);

      final req = adapter.requests.single;
      expect(req.method, 'POST');
      expect(req.path, '/study-requests/receipt/scan');
      expect(req.data, isA<FormData>());
      expect((req.data as FormData).files.single.key, 'receipt');
      expect(scan.isFromToday, isTrue);
      expect(scan.todayMatch, '2026-10-02');
      expect(scan.amountCandidates, [350000, 250000.5]);
      expect(scan.suggestedAmount, 350000);
    });

    test('an old receipt is not from today and has no suggested amount when absent', () async {
      adapter.queueJson({
        'dates': ['2026-06-23'],
        'todayMatch': null,
        'amountCandidates': <num>[],
        'suggestedAmount': null,
      });

      final scan = await api.scanReceipt(receipt);

      expect(scan.isFromToday, isFalse);
      expect(scan.dates, ['2026-06-23']);
      expect(scan.suggestedAmount, isNull);
    });

    test('create sends the receipt file and the price as multipart fields', () async {
      adapter.queueJson({
        'id': 'sr-1',
        'centerId': 'center-1',
        'createdById': 'user-1',
        'patientName': 'Test Patient',
        'modality': 'CT',
        'status': 'PENDING',
        'clinicalData': 'x',
        'clinicalQuestion': 'y',
        'createdAt': '2026-10-02T08:00:00.000Z',
      });

      await api.create(
        patientName: 'Test Patient',
        modality: Modality.ct,
        clinicalData: 'x',
        clinicalQuestion: 'y',
        accessionCode: 'ACC-TEST0001',
        price: 350000,
        receipt: receipt,
      );

      final form = adapter.requests.single.data as FormData;
      expect(adapter.requests.single.path, '/study-requests');
      expect(form.files.map((f) => f.key), contains('receipt'));
      expect(form.fields.firstWhere((f) => f.key == 'price').value, '350000');
    });
  });
}
