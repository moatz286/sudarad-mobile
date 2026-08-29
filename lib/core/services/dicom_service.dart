import 'package:flutter/services.dart';

/// Base type for events streamed from the native DICOM listener over
/// [DicomService.events]. One DIMSE association (a scanner sending a study)
/// typically produces: one [DicomAssociationOpened], one
/// [DicomFileReceived] per instance, then either [DicomTransferComplete] or
/// [DicomListenerError], then [DicomAssociationClosed].
sealed class DicomEvent {}

/// A scanner/modality opened a DIMSE association with us. [callingAE] is
/// the AE title it identified itself with (for display/diagnostics only —
/// it is not validated against anything).
class DicomAssociationOpened extends DicomEvent {
  final String callingAE;
  DicomAssociationOpened(this.callingAE);
}

/// One DICOM instance (file) was received and written to native storage
/// at [filePath]. Fired once per C-STORE within the association.
class DicomFileReceived extends DicomEvent {
  final String studyUID;
  final String fileName;
  final String filePath;
  final int fileSize;
  DicomFileReceived({
    required this.studyUID,
    required this.fileName,
    required this.filePath,
    required this.fileSize,
  });
}

/// The scanner finished sending a study: [fileCount] instances were
/// received for [studyUID]. This is the signal to hand the study off to
/// the upload pipeline.
class DicomTransferComplete extends DicomEvent {
  final String studyUID;
  final int fileCount;
  DicomTransferComplete({required this.studyUID, required this.fileCount});
}

/// The DIMSE association was closed (normally, after a transfer completes).
class DicomAssociationClosed extends DicomEvent {
  DicomAssociationClosed();
}

/// The native listener reported a failure (e.g. malformed DIMSE traffic,
/// association rejected, I/O error writing a received file).
class DicomListenerError extends DicomEvent {
  final String message;
  DicomListenerError(this.message);
}

/// Thin wrapper around the native `DicomListenerPlugin` (Kotlin), which runs
/// a minimal DICOM DIMSE (C-STORE SCP) server on port 11112 in a background
/// thread pool on the Android side. All DICOM parsing happens natively —
/// this class only marshals method/event channel calls.
class DicomService {
  static const _methodChannel = MethodChannel('io.sudarad/dicom_listener');
  static const _eventChannel = EventChannel('io.sudarad/dicom_events');

  static const int defaultPort = 11112;
  static const String defaultAeTitle = 'SUDARAD_TABLET';

  Stream<DicomEvent>? _eventStream;

  /// Starts the native C-STORE SCP server bound to [port] with the given
  /// [aeTitle] (must match what the technician configured as the
  /// destination AE title on the scanner console). Returns true if the
  /// native side reports the socket bound successfully; false typically
  /// means the port is already in use or a permission was denied. This
  /// should be paired with the Android foreground service
  /// ([ForegroundTaskService]) so the listener survives backgrounding.
  Future<bool> startListening({
    int port = defaultPort,
    String aeTitle = defaultAeTitle,
  }) async {
    final result = await _methodChannel.invokeMethod<Map>('startListening', {
      'port': port,
      'aeTitle': aeTitle,
    });
    return (result?['success'] as bool?) ?? false;
  }

  /// Tears down the native listener and closes the port. Safe to call even
  /// if not currently listening.
  Future<void> stopListening() async {
    await _methodChannel.invokeMethod('stopListening');
  }

  /// Queries the native side for the listener's current state (whether it's
  /// running, bound port/AE title, etc.) — used to resync UI after e.g. a
  /// screen re-mount, since the listener's lifecycle is independent of any
  /// particular Flutter widget.
  Future<Map<String, dynamic>> getStatus() async {
    final result = await _methodChannel.invokeMethod<Map>('getStatus');
    return Map<String, dynamic>.from(result ?? {});
  }

  /// Broadcast stream of [DicomEvent]s pushed from the native listener over
  /// the `io.sudarad/dicom_events` event channel. Lazily subscribed on
  /// first access and cached — the underlying platform stream stays alive
  /// for the lifetime of this [DicomService] instance, not per-listener.
  Stream<DicomEvent> get events {
    _eventStream ??= _eventChannel
        .receiveBroadcastStream()
        .map((event) => _parseEvent(Map<String, dynamic>.from(event as Map)));
    return _eventStream!;
  }

  /// Translates the raw `{type, ...}` map sent from Kotlin into a typed
  /// [DicomEvent]. An unrecognized `type` is surfaced as a
  /// [DicomListenerError] rather than thrown, so a native/Dart protocol
  /// mismatch degrades to a visible error instead of crashing the stream.
  DicomEvent _parseEvent(Map<String, dynamic> event) {
    final type = event['type'] as String;
    switch (type) {
      case 'ASSOCIATION_OPENED':
        return DicomAssociationOpened(event['callingAE'] as String? ?? '');
      case 'FILE_RECEIVED':
        return DicomFileReceived(
          studyUID: event['studyUID'] as String,
          fileName: event['fileName'] as String,
          filePath: event['filePath'] as String,
          fileSize: (event['fileSize'] as num?)?.toInt() ?? 0,
        );
      case 'TRANSFER_COMPLETE':
        return DicomTransferComplete(
          studyUID: event['studyUID'] as String,
          fileCount: (event['fileCount'] as num?)?.toInt() ?? 0,
        );
      case 'ASSOCIATION_CLOSED':
        return DicomAssociationClosed();
      case 'ERROR':
        return DicomListenerError(event['message'] as String? ?? 'Unknown error');
      default:
        return DicomListenerError('Unknown event type: $type');
    }
  }
}
