import 'package:flutter_test/flutter_test.dart';
import 'package:sudarad_mobile/core/models/upload_item.dart';
import 'package:sudarad_mobile/core/services/upload_service.dart';

import '../../support/fake_http_client_adapter.dart';

UploadItem _item(UploadSource source, {String? linkedRequestId}) => UploadItem(
      id: 'item-1',
      studyInstanceUID: '1.2.3',
      filePaths: const [],
      patientName: 'Test Patient',
      modality: 'CT',
      source: source,
      linkedStudyRequestId: linkedRequestId,
    );

void main() {
  late FakeHttpClientAdapter adapter;
  late UploadService service;

  setUp(() {
    adapter = installFakeAdapter();
    service = UploadService();
  });

  for (final source in [UploadSource.dicomListener, UploadSource.usbImport, UploadSource.deviceUpload]) {
    test('a technician-mode ${source.name} upload with no linked request is refused before anything is sent', () async {
      final item = _item(source);

      await expectLater(
        service.run(item, onProgress: (_) {}),
        throwsA(isA<UnlinkedUploadException>()),
      );

      expect(adapter.requests, isEmpty, reason: 'no study may be created on the server');
      expect(item.status, UploadStatus.failed);
      expect(item.error, UnlinkedUploadException.message);
      expect(item.studyId, isNull);
    });

    test('a ${source.name} upload that is linked proceeds to create the study', () async {
      adapter
        ..queueJson({'id': 'study-1'}) // auto-ingest
        ..queueJson({}) // finalize
        ..queueJson({
          'id': 'req-1',
          'centerId': 'center-1',
          'createdById': 'user-1',
          'patientName': 'Test Patient',
          'modality': 'CT',
          'status': 'UPLOADED',
          'clinicalData': 'x',
          'clinicalQuestion': 'y',
          'createdAt': '2026-10-02T08:00:00.000Z',
        }); // link-study
      final item = _item(source, linkedRequestId: 'req-1');

      // No files to upload, so it runs ingest -> finalize -> link and completes.
      await service.run(item, onProgress: (_) {});

      expect(adapter.requests.first.path, '/studies/auto-ingest');
      expect(adapter.requests.map((r) => r.path), contains('/study-requests/req-1/link-study'));
      expect(item.status, UploadStatus.completed);
    });
  }

  test('a manual (non-technician) upload is not subject to the link requirement', () async {
    adapter.queueJson({'id': 'study-1'});
    final item = _item(UploadSource.manual);

    await service.run(item, onProgress: (_) {});

    expect(adapter.requests.first.path, '/studies/auto-ingest');
  });
}
