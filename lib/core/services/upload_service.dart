import 'dart:io';
import 'dart:math';
import '../api/studies_api.dart';
import '../api/study_requests_api.dart';
import '../models/study_request.dart';
import '../models/upload_item.dart';
import 'storage_service.dart';

const int kChunkSizeBytes = 5 * 1024 * 1024; // 5MB
const int kMaxChunkAttempts = 3;

/// Executes the real backend upload pipeline for one [UploadItem]:
/// auto-ingest -> per-file (init -> chunk loop -> complete) -> finalize.
/// Persists progress to Hive after every step so the queue can resume after
/// an app restart. Each chunk retries up to [kMaxChunkAttempts] times with
/// exponential backoff before the whole item is marked failed.
class UploadService {
  final StudiesApi _studiesApi;
  final StudyRequestsApi _studyRequestsApi;

  UploadService({StudiesApi? studiesApi, StudyRequestsApi? studyRequestsApi})
      : _studiesApi = studiesApi ?? StudiesApi(),
        _studyRequestsApi = studyRequestsApi ?? StudyRequestsApi();

  /// Runs the full pipeline. Calls [onProgress] after every state change so
  /// the caller (upload_provider) can update its Riverpod state and re-save
  /// to Hive.
  Future<void> run(
    UploadItem item, {
    required void Function(UploadItem) onProgress,
  }) async {
    try {
      if (item.studyId == null) {
        item.status = UploadStatus.ingesting;
        onProgress(item);

        item.studyId = await _studiesApi.autoIngest(
          studyInstanceUID: item.studyInstanceUID,
          patientName: item.patientName,
          modality: item.modality,
          source: switch (item.source) {
            UploadSource.dicomListener => 'mobile-listener',
            UploadSource.usbImport => 'mobile-usb',
            UploadSource.manual => 'mobile-manual',
          },
        );
        onProgress(item);
      }

      item.status = UploadStatus.uploading;
      onProgress(item);

      for (var i = item.currentFileIndex; i < item.filePaths.length; i++) {
        final path = item.filePaths[i];
        await _uploadFile(item, path, onProgress);
        item.currentFileIndex = i + 1;
        item.progress = item.currentFileIndex / item.totalFiles;
        onProgress(item);
      }

      await _studiesApi.finalize(item.studyId!);

      item.status = UploadStatus.linking;
      onProgress(item);
      await _tryLink(item);

      item.status = UploadStatus.completed;
      item.progress = 1;
      item.error = null;
      onProgress(item);
    } catch (e) {
      item.status = UploadStatus.failed;
      item.error = e.toString();
      onProgress(item);
      rethrow;
    }
  }

  Future<void> _uploadFile(
    UploadItem item,
    String path,
    void Function(UploadItem) onProgress,
  ) async {
    final file = File(path);
    final fileSize = await file.length();
    final totalChunks = max(1, (fileSize / kChunkSizeBytes).ceil());
    final fileName = path.split('/').last;

    final sessionId = await _studiesApi.uploadInit(
      studyId: item.studyId!,
      fileName: fileName,
      fileSize: fileSize,
      totalChunks: totalChunks,
    );

    final raf = await file.open();
    try {
      for (var chunkIndex = 0; chunkIndex < totalChunks; chunkIndex++) {
        final bytes = await raf.read(kChunkSizeBytes);
        if (bytes.isEmpty) break;

        await _uploadChunkWithRetry(
          item: item,
          sessionId: sessionId,
          chunkIndex: chunkIndex,
          totalChunks: totalChunks,
          bytes: bytes,
        );
      }
    } finally {
      await raf.close();
    }

    await _studiesApi.uploadChunkComplete(
      studyId: item.studyId!,
      uploadSessionId: sessionId,
      fileName: fileName,
    );
  }

  Future<void> _uploadChunkWithRetry({
    required UploadItem item,
    required String sessionId,
    required int chunkIndex,
    required int totalChunks,
    required List<int> bytes,
  }) async {
    var attempt = 0;
    while (true) {
      try {
        await _studiesApi.uploadChunk(
          studyId: item.studyId!,
          uploadSessionId: sessionId,
          chunkIndex: chunkIndex,
          totalChunks: totalChunks,
          bytes: bytes,
        );
        return;
      } catch (e) {
        attempt++;
        if (attempt >= kMaxChunkAttempts) rethrow;
        await Future.delayed(Duration(seconds: pow(2, attempt).toInt()));
      }
    }
  }

  Future<void> _tryLink(UploadItem item) async {
    if (item.linkedStudyRequestId != null) {
      await _studyRequestsApi.linkStudy(
        item.linkedStudyRequestId!,
        item.studyId!,
      );
      return;
    }

    // No manual link chosen — attempt an automatic match so the study
    // request doesn't sit unmatched forever.
    try {
      final match = await _studyRequestsApi.match(patientId: item.patientName);
      if (match != null && match.status == StudyRequestStatus.pending) {
        await _studyRequestsApi.linkStudy(match.id, item.studyId!);
        item.linkedStudyRequestId = match.id;
      }
    } catch (_) {
      // Leave unlinked — the user can link manually from
      // LinkStudyRequestScreen later.
    }
  }

  Future<void> persist(UploadItem item) => StorageService.instance.saveUpload(item);
}
