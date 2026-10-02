import 'dart:io';
import 'dart:math';
import '../api/studies_api.dart';
import '../api/study_requests_api.dart';
import '../models/study_request.dart';
import '../models/upload_item.dart';
import '../utils/error_message.dart';
import 'storage_service.dart';

const int kChunkSizeBytes = 5 * 1024 * 1024; // 5MB
const int kMaxChunkAttempts = 3;

/// Thrown when a technician-mode upload has no study request to link to.
class UnlinkedUploadException implements Exception {
  const UnlinkedUploadException();

  static const message =
      'This study is not linked to a study request. Link it to a pending request before uploading.';

  @override
  String toString() => message;
}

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
      // Technician-mode uploads (listener / USB / device zip) must belong to
      // a study request. Checked before anything is sent, so an unlinked
      // study (including items queued by an older app version) never creates
      // a study on the server.
      if (item.source != UploadSource.manual && item.linkedStudyRequestId == null) {
        throw const UnlinkedUploadException();
      }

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
            UploadSource.deviceUpload => 'mobile-device-zip',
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
      item.error = e is UnlinkedUploadException
          ? UnlinkedUploadException.message
          : extractApiErrorMessage(e, fallback: 'Upload failed. Please try again.');
      onProgress(item);
      rethrow;
    }
  }

  /// Uploads one file in [kChunkSizeBytes] chunks: opens an upload session
  /// on the backend, streams chunks sequentially (not in parallel, to keep
  /// memory bounded and preserve ordering), then tells the backend the file
  /// is complete.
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

  /// Uploads a single chunk, retrying up to [kMaxChunkAttempts] times with
  /// exponential backoff (2s, 4s, 8s...) before giving up and rethrowing —
  /// covers transient network blips without failing the whole item over a
  /// single dropped chunk.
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

  /// Links the uploaded study to a study request: uses the request the user
  /// explicitly picked ([UploadItem.linkedStudyRequestId]) if any, otherwise
  /// tries to auto-match by patient name/ID and links only if that match is
  /// still pending. Auto-match failures are swallowed — an unmatched study
  /// just stays available for manual linking later.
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

  /// Saves [item]'s current state to Hive so the queue can resume correctly
  /// after an app restart.
  Future<void> persist(UploadItem item) => StorageService.instance.saveUpload(item);
}
