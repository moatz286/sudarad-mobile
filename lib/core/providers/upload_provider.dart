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

  void enqueue(UploadItem item) {
    state = [item, ...state];
    _service.persist(item);
    _pending.add(item.id);
    _drainQueue();
  }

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

  void _onProgress(UploadItem item) {
    _service.persist(item);
    state = [
      for (final e in state)
        if (e.id == item.id) item else e,
    ];
  }

  void retry(String id) {
    final item = state.firstWhere((e) => e.id == id);
    item.status = UploadStatus.queued;
    item.error = null;
    _onProgress(item);
    _pending.add(id);
    _drainQueue();
  }

  void pause(String id) {
    final item = state.firstWhere((e) => e.id == id);
    if (item.status == UploadStatus.queued) {
      _pending.remove(id);
      item.status = UploadStatus.paused;
      _onProgress(item);
    }
  }

  void resume(String id) => retry(id);

  void remove(String id) {
    _pending.remove(id);
    state = state.where((e) => e.id != id).toList();
    StorageService.instance.deleteUpload(id);
  }
}

final uploadQueueProvider =
    StateNotifierProvider<UploadQueueNotifier, List<UploadItem>>((ref) {
  return UploadQueueNotifier();
});

final activeUploadCountProvider = Provider<int>((ref) {
  final items = ref.watch(uploadQueueProvider);
  return items
      .where((e) =>
          e.status == UploadStatus.uploading ||
          e.status == UploadStatus.ingesting ||
          e.status == UploadStatus.linking ||
          e.status == UploadStatus.queued)
      .length;
});
