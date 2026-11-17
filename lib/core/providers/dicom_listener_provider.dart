import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:uuid/uuid.dart';
import '../api/study_requests_api.dart';
import '../models/study_request.dart';
import '../models/upload_item.dart';
import '../services/dicom_service.dart';
import '../services/local_notification_service.dart';
import '../services/storage_service.dart';
import '../utils/dicom_tag_reader.dart';
import 'upload_provider.dart';

/// Lifecycle of one study as it comes in over the native DICOM listener:
/// files still arriving, transfer done, auto-matched to a study request,
/// (unused today, reserved) being linked, or handed off to [uploadQueueProvider].
enum DicomStudyStatus { receiving, ready, matched, linking, queued }

/// One study received (or being received) by the DICOM listener, tracked
/// client-side until it's queued for upload or dismissed.
class PendingDicomStudy {
  final String studyUID;
  final List<String> files;
  final DicomStudyStatus status;
  final StudyRequest? matchedRequest;
  final String? modality;
  final String? patientName;
  final String? error;
  final DateTime receivedAt;

  const PendingDicomStudy({
    required this.studyUID,
    required this.files,
    required this.status,
    this.matchedRequest,
    this.modality,
    this.patientName,
    this.error,
    required this.receivedAt,
  });

  PendingDicomStudy copyWith({
    List<String>? files,
    DicomStudyStatus? status,
    StudyRequest? matchedRequest,
    String? modality,
    String? patientName,
    String? error,
  }) {
    return PendingDicomStudy(
      studyUID: studyUID,
      files: files ?? this.files,
      status: status ?? this.status,
      matchedRequest: matchedRequest ?? this.matchedRequest,
      modality: modality ?? this.modality,
      patientName: patientName ?? this.patientName,
      error: error,
      receivedAt: receivedAt,
    );
  }
}

/// State for [DicomListenerNotifier]: whether the native listener is
/// running, its configured port/AE title, and every study currently in
/// flight (received-but-not-yet-queued).
class DicomListenerState {
  final bool isListening;
  final int port;
  final String aeTitle;
  final Map<String, PendingDicomStudy> pendingStudies;
  final String? error;

  const DicomListenerState({
    this.isListening = false,
    this.port = DicomService.defaultPort,
    this.aeTitle = DicomService.defaultAeTitle,
    this.pendingStudies = const {},
    this.error,
  });

  DicomListenerState copyWith({
    bool? isListening,
    String? aeTitle,
    Map<String, PendingDicomStudy>? pendingStudies,
    String? error,
  }) {
    return DicomListenerState(
      isListening: isListening ?? this.isListening,
      port: port,
      aeTitle: aeTitle ?? this.aeTitle,
      pendingStudies: pendingStudies ?? this.pendingStudies,
      error: error,
    );
  }
}

/// Orchestrates the native [DicomService] listener: starts/stops it,
/// consumes its event stream to build up [PendingDicomStudy] entries as
/// files arrive, attempts to auto-match a completed study to a pending
/// study request by reading its DICOM tags, and hands matched/confirmed
/// studies off to [uploadQueueProvider] to actually upload.
class DicomListenerNotifier extends StateNotifier<DicomListenerState> {
  DicomListenerNotifier(this._ref)
    : super(
        DicomListenerState(
          aeTitle:
              StorageService.instance.aeTitle ?? DicomService.defaultAeTitle,
        ),
      );

  final Ref _ref;
  final DicomService _dicomService = DicomService();
  final StudyRequestsApi _studyRequestsApi = StudyRequestsApi();
  StreamSubscription<DicomEvent>? _subscription;

  /// Must match whatever the technician programs into the scanner console
  /// as the destination AE title. Only changeable while stopped — the
  /// listener socket is already bound with the old value otherwise.
  void setAeTitle(String value) {
    if (state.isListening) return;
    final sanitized = value.trim().toUpperCase();
    if (sanitized.isEmpty || sanitized.length > 16) return;
    StorageService.instance.setAeTitle(sanitized);
    state = state.copyWith(aeTitle: sanitized);
  }

  /// Starts the native listener on the current port/AE title and begins
  /// consuming its event stream. On native failure (e.g. port already in
  /// use), sets [DicomListenerState.error] instead of throwing.
  Future<void> start() async {
    final ok = await _dicomService.startListening(
      port: state.port,
      aeTitle: state.aeTitle,
    );
    if (!ok) {
      state = state.copyWith(error: 'Failed to start DICOM listener');
      return;
    }
    state = state.copyWith(isListening: true, error: null);
    // The "Waiting for scanner..." persistent notification is now managed
    // entirely natively (DicomForegroundService, started/stopped alongside
    // the ServerSocket itself in DicomListenerPlugin.kt) — see the
    // connectedDevice-vs-dataSync foreground-service-type split.
    _subscription = _dicomService.events.listen(_onEvent);
  }

  /// Stops the native listener and cancels the event subscription. Any
  /// [DicomListenerState.pendingStudies] already tracked are left as-is
  /// (not cleared) so the technician can still act on studies received
  /// before stopping.
  Future<void> stop() async {
    await _dicomService.stopListening();
    await _subscription?.cancel();
    _subscription = null;
    state = state.copyWith(isListening: false);
  }

  /// Folds one native [DicomEvent] into state: accumulates file paths per
  /// study as they arrive, and on [DicomTransferComplete] marks the study
  /// `ready`, fires the "study received" local notification, and kicks off
  /// [_attemptAutoMatch].
  void _onEvent(DicomEvent event) {
    switch (event) {
      case DicomAssociationOpened():
        break;
      case DicomFileReceived(:final studyUID, :final filePath):
        final existing = state.pendingStudies[studyUID];
        final updated = (existing ??
                PendingDicomStudy(
                  studyUID: studyUID,
                  files: const [],
                  status: DicomStudyStatus.receiving,
                  receivedAt: DateTime.now(),
                ))
            .copyWith(files: [...(existing?.files ?? []), filePath]);
        state = state.copyWith(pendingStudies: {
          ...state.pendingStudies,
          studyUID: updated,
        });
      case DicomTransferComplete(:final studyUID, :final fileCount):
        final existing = state.pendingStudies[studyUID];
        if (existing == null) return;
        state = state.copyWith(pendingStudies: {
          ...state.pendingStudies,
          studyUID: existing.copyWith(status: DicomStudyStatus.ready),
        });
        LocalNotificationService.instance.showStudyReceived(studyUID: studyUID, fileCount: fileCount);
        _attemptAutoMatch(studyUID);
      case DicomAssociationClosed():
        break;
      case DicomListenerError(:final message):
        state = state.copyWith(error: message);
    }
  }

  /// Reads DICOM tags (accession number, patient ID, modality, patient
  /// name) off the first received file, updates the study's display fields,
  /// then tries to find a matching pending study request by those
  /// identifiers. Leaves the study in `ready` state (for manual linking) if
  /// no tags to match on are present or the match call fails — this is a
  /// convenience, not a requirement for uploading.
  Future<void> _attemptAutoMatch(String studyUID) async {
    final study = state.pendingStudies[studyUID];
    if (study == null || study.files.isEmpty) return;

    final tags = await readDicomTags(study.files.first);
    state = state.copyWith(pendingStudies: {
      ...state.pendingStudies,
      studyUID: study.copyWith(
        modality: tags.modality,
        patientName: tags.patientName,
      ),
    });

    if (tags.accessionNumber == null && tags.patientId == null) return;

    try {
      final match = await _studyRequestsApi.match(
        accessionNumber: tags.accessionNumber,
        patientId: tags.patientId,
      );
      final current = state.pendingStudies[studyUID];
      if (match != null &&
          match.status == StudyRequestStatus.pending &&
          current != null) {
        state = state.copyWith(pendingStudies: {
          ...state.pendingStudies,
          studyUID: current.copyWith(
            status: DicomStudyStatus.matched,
            matchedRequest: match,
          ),
        });
      }
    } catch (_) {
      // Leave as "ready" — user links manually.
    }
  }

  /// Queues the study for upload (via the global upload provider) and
  /// optionally links it to [studyRequestId] once uploaded. [modality] must
  /// already be resolved to one of the backend's supported values — the raw
  /// DICOM tag (e.g. "OT", "US") isn't necessarily one of them, so callers
  /// resolve it via `Modality.fromDicomTag`/a manual picker before calling
  /// this (see `direct_receive_screen.dart`), the same way USB import does.
  ///
  /// Returns false (and queues nothing) if there is no request to link to:
  /// studies received in technician mode can't be uploaded unlinked.
  bool linkAndQueueUpload(String studyUID, {String? studyRequestId, required Modality modality}) {
    final study = state.pendingStudies[studyUID];
    if (study == null) return false;
    final linkedRequestId = studyRequestId ?? study.matchedRequest?.id;
    if (linkedRequestId == null) return false;

    final item = UploadItem(
      id: const Uuid().v4(),
      studyInstanceUID: studyUID,
      filePaths: study.files,
      patientName: study.patientName ?? study.matchedRequest?.patientName ?? 'Unknown',
      modality: modality.toJson(),
      source: UploadSource.dicomListener,
      linkedStudyRequestId: linkedRequestId,
    );
    _ref.read(uploadQueueProvider.notifier).enqueue(item);

    state = state.copyWith(pendingStudies: {
      ...state.pendingStudies,
      studyUID: study.copyWith(status: DicomStudyStatus.queued),
    });
    return true;
  }

  /// Removes a study from [DicomListenerState.pendingStudies] without
  /// uploading it (e.g. the technician decides not to upload a duplicate).
  void dismiss(String studyUID) {
    final updated = {...state.pendingStudies}..remove(studyUID);
    state = state.copyWith(pendingStudies: updated);
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }
}

/// Drives the technician "direct receive" DICOM-listener flow.
final dicomListenerProvider =
    StateNotifierProvider<DicomListenerNotifier, DicomListenerState>((ref) {
  return DicomListenerNotifier(ref);
});
