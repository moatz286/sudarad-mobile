import 'package:flutter_test/flutter_test.dart';
import 'package:sudarad_mobile/core/models/upload_item.dart';
import 'package:sudarad_mobile/core/services/upload_service.dart';

import '../../support/fake_http_client_adapter.dart';

UploadItem _item(UploadSource source, {String? linkedRequestId, String? studyId}) => UploadItem(
      id: 'item-1',
      studyInstanceUID: '1.2.3',
      filePaths: const [],
      patientName: 'Test Patient',
      modality: 'CT',
      source: source,
      linkedStudyRequestId: linkedRequestId,
      studyId: studyId,
    );

void main() {
  late FakeHttpClientAdapter adapter;
  late UploadService service;

  setUp(() {
    adapter = installFakeAdapter();
    service = UploadService();
  });

  for (final source in UploadSource.values) {
    test('a ${source.name} upload with no linked request is refused before anything is sent', () async {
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

    test('a linked ${source.name} upload creates the study already linked, with no separate link call', () async {
      adapter
        ..queueJson({'id': 'study-1'}) // auto-ingest
        ..queueJson({}); // finalize
      final item = _item(source, linkedRequestId: 'req-1');

      // No files to upload, so it runs ingest -> finalize and completes.
      await service.run(item, onProgress: (_) {});

      final ingest = adapter.requests.first;
      expect(ingest.path, '/studies/auto-ingest');
      expect((ingest.data as Map)['studyRequestId'], 'req-1');
      expect(adapter.requests.map((r) => r.path), isNot(contains('/study-requests/req-1/link-study')));
      expect(item.studyId, 'study-1');
      expect(item.status, UploadStatus.completed);
    });
  }

  test('a resumed item still calls the idempotent ingest, so an older unlinked study gets adopted by its request', () async {
    adapter
      ..queueJson({'id': 'study-existing'})
      ..queueJson({});
    final item = _item(UploadSource.usbImport, linkedRequestId: 'req-1', studyId: 'study-existing');

    await service.run(item, onProgress: (_) {});

    expect(adapter.requests.first.path, '/studies/auto-ingest');
    expect((adapter.requests.first.data as Map)['studyRequestId'], 'req-1');
  });

  test('a server refusal (e.g. the request was cancelled) fails the item with the server message', () async {
    adapter.queueError({'message': 'Study request is CANCELLED, not PENDING'}, statusCode: 400);
    final item = _item(UploadSource.deviceUpload, linkedRequestId: 'req-1');

    await expectLater(service.run(item, onProgress: (_) {}), throwsA(anything));

    expect(item.status, UploadStatus.failed);
    expect(item.error, contains('not PENDING'));
  });
}
