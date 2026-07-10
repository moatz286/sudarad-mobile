import 'package:flutter/services.dart';

sealed class DicomEvent {}

class DicomAssociationOpened extends DicomEvent {
  final String callingAE;
  DicomAssociationOpened(this.callingAE);
}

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

class DicomTransferComplete extends DicomEvent {
  final String studyUID;
  final int fileCount;
  DicomTransferComplete({required this.studyUID, required this.fileCount});
}

class DicomAssociationClosed extends DicomEvent {
  DicomAssociationClosed();
}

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

  Future<void> stopListening() async {
    await _methodChannel.invokeMethod('stopListening');
  }

  Future<Map<String, dynamic>> getStatus() async {
    final result = await _methodChannel.invokeMethod<Map>('getStatus');
    return Map<String, dynamic>.from(result ?? {});
  }

  Stream<DicomEvent> get events {
    _eventStream ??= _eventChannel
        .receiveBroadcastStream()
        .map((event) => _parseEvent(Map<String, dynamic>.from(event as Map)));
    return _eventStream!;
  }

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
