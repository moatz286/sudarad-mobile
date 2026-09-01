import 'dart:collection';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/upload_item.dart';
import '../services/foreground_task_service.dart';
import '../services/storage_service.dart';
import '../services/upload_service.dart';

/// Global upload queue, backed by Hive so it survives app restart. Rendered
/// as a persistent tray (UploadTray widget) on every screen.
class UploadQueueNotifier extends StateNotifier<List<UploadItem>> {
  UploadQueueNotifier() : super(const []) {
    _loadFromDisk();
  }

  final UploadService _service = UploadService();
  static const int _maxConcurrent = 2;
  int _activeCount = 0;
  final Queue<String> _pending = Queue();

  /// Restores the queue from Hive at startup. Any item that was mid-flight
  /// when the app was last killed (uploading/ingesting/linking) can't
  /// actually be resumed mid-request, so it's demoted to `paused` rather
  /// than left looking falsely "in progress"; anything that was merely
  /// `queued` is re-added to the in-memory pending queue to resume normally.
  void _loadFromDisk() {
    final items = StorageService.instance.getAllUploads();
    state = items;
    for (final item in items) {
      if (item.status == UploadStatus.uploading ||
          item.status == UploadStatus.ingesting ||
          item.status == UploadStatus.linking) {
        // App was killed mid-upload — mark resumable as paused rather than
        // silently pretending it's still in progress.
        item.status = UploadStatus.paused;
        _service.persist(item);
      }
      if (item.status == UploadStatus.queued) {
        _pending.add(item.id);
      }
    }
    _drainQueue();
  }

  /// Adds a new item to the front of the queue, persists it, and attempts
  /// to start it immediately (subject to the [_maxConcurrent] cap).
  void enqueue(UploadItem item) {
    state = [item, ...state];
    _service.persist(item);
    _pending.add(item.id);
    _drainQueue();
  }

  /// Starts pending items until [_maxConcurrent] uploads are running.
  /// Called after any event that could free up or add capacity (an upload
  /// finishing, a new enqueue, a retry).
  void _drainQueue() {
    while (_activeCount < _maxConcurrent && _pending.isNotEmpty) {
      final id = _pending.removeFirst();
      final item = state.firstWhere((e) => e.id == id, orElse: () => state.first);
      if (item.id != id) continue;
      _activeCount++;
      _runItem(item);
    }
  }

  Future<void> _runItem(UploadItem item) async {
    // dataSync-typed foreground service — only alive while a study is
    // actually being transferred, so it never touches Android 14's
    // dataSync time cap the way running it for the whole DICOM-listening
    // session would (see DicomForegroundService for the listening phase,
    // which uses connectedDevice instead).
    // _activeCount is already incremented (in _drainQueue) before this runs,
    // so ==1 here means "this is the first concurrently active upload".
    if (_activeCount == 1) {
      await ForegroundTaskService.start(text: 'Uploading study...');
    }
    try {
      await _service.run(item, onProgress: _onProgress);
    } catch (_) {
      // Failure state already recorded on the item by UploadService.
    } finally {
      _activeCount--;
      if (_activeCount == 0) {
        await ForegroundTaskService.stop();
      }
      _drainQueue();
    }
  }

  /// [UploadService]'s progress callback: persists the item's latest state
  /// to Hive and replaces it in the in-memory list so listeners rebuild.
  void _onProgress(UploadItem item) {
    _service.persist(item);
    state = [
      for (final e in state)
        if (e.id == item.id) item else e,
    ];
  }

  /// Re-queues a failed (or paused) item from the start — the pipeline has
  /// no partial-resume for a failed item, so this restarts its whole
  /// ingest/upload/finalize sequence.
  void retry(String id) {
    final item = state.firstWhere((e) => e.id == id);
    item.status = UploadStatus.queued;
    item.error = null;
    _onProgress(item);
    _pending.add(id);
    _drainQueue();
  }

  /// Pauses an item that's still waiting in the queue (hasn't started
  /// uploading yet) — an already-running upload can't be paused mid-flight,
  /// so this only affects `queued` items.
  void pause(String id) {
    final item = state.firstWhere((e) => e.id == id);
    if (item.status == UploadStatus.queued) {
      _pending.remove(id);
      item.status = UploadStatus.paused;
      _onProgress(item);
    }
  }

  /// Resumes a paused item — identical to [retry] since neither case can
  /// pick up mid-upload.
  void resume(String id) => retry(id);

  /// Removes an item from the queue and its persisted Hive record entirely
  /// (e.g. the user dismisses a completed or permanently-failed upload).
  void remove(String id) {
    _pending.remove(id);
    state = state.where((e) => e.id != id).toList();
    StorageService.instance.deleteUpload(id);
  }

  /// Empties the queue (in-memory and on disk) — called on login/logout
  /// since this provider isn't scoped per-account (see [StorageService.
  /// clearAllUploads]). Doesn't stop an upload already in flight; that one
  /// finishes (or fails) on its own and its final `persist()` call — the
  /// only remaining trace of it — is harmless since nothing will read the
  /// box back into `state` under the wrong account.
  void clear() {
    _pending.clear();
    state = const [];
    StorageService.instance.clearAllUploads();
  }
}

/// App-wide upload queue, feeding the persistent [UploadTray] shown across
/// every technician screen.
final uploadQueueProvider =
    StateNotifierProvider<UploadQueueNotifier, List<UploadItem>>((ref) {
  return UploadQueueNotifier();
});
