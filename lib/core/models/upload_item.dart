enum UploadStatus {
  queued,
  ingesting,
  uploading,
  paused,
  failed,
  linking,
  completed;

  static UploadStatus fromName(String value) =>
      UploadStatus.values.firstWhere((e) => e.name == value,
          orElse: () => UploadStatus.queued);
}

/// Where the files backing this upload came from — purely informational,
/// shown in the UI so the user knows which pipeline produced it.
enum UploadSource {
  dicomListener,
  usbImport,
  deviceUpload,
  manual;

  static UploadSource fromName(String value) =>
      UploadSource.values.firstWhere((e) => e.name == value,
          orElse: () => UploadSource.manual);
}

/// A single study's upload job. Persisted to a Hive box as a plain
/// `Map<String, dynamic>` (no generated TypeAdapter needed — every field
/// here is a type Hive supports natively) so the queue survives app restart.
class UploadItem {
  final String id;
  final String studyInstanceUID;
  final List<String> filePaths;
  final String patientName;
  final String modality;
  final UploadSource source;

  String? studyId;
  int currentFileIndex;
  UploadStatus status;
  double progress;
  String? error;
  int attempts;
  String? linkedStudyRequestId;
  final DateTime createdAt;

  UploadItem({
    required this.id,
    required this.studyInstanceUID,
    required this.filePaths,
    required this.patientName,
    required this.modality,
    required this.source,
    this.studyId,
    this.currentFileIndex = 0,
    this.status = UploadStatus.queued,
    this.progress = 0,
    this.error,
    this.attempts = 0,
    this.linkedStudyRequestId,
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  int get totalFiles => filePaths.length;

  Map<String, dynamic> toMap() => {
        'id': id,
        'studyInstanceUID': studyInstanceUID,
        'filePaths': filePaths,
        'patientName': patientName,
        'modality': modality,
        'source': source.name,
        'studyId': studyId,
        'currentFileIndex': currentFileIndex,
        'status': status.name,
        'progress': progress,
        'error': error,
        'attempts': attempts,
        'linkedStudyRequestId': linkedStudyRequestId,
        'createdAt': createdAt.toIso8601String(),
      };

  factory UploadItem.fromMap(Map<dynamic, dynamic> map) {
    return UploadItem(
      id: map['id'] as String,
      studyInstanceUID: map['studyInstanceUID'] as String,
      filePaths: (map['filePaths'] as List).cast<String>(),
      patientName: map['patientName'] as String? ?? 'Unknown',
      modality: map['modality'] as String? ?? '',
      source: UploadSource.fromName(map['source'] as String? ?? 'manual'),
      studyId: map['studyId'] as String?,
      currentFileIndex: map['currentFileIndex'] as int? ?? 0,
      status: UploadStatus.fromName(map['status'] as String? ?? 'queued'),
      progress: (map['progress'] as num?)?.toDouble() ?? 0,
      error: map['error'] as String?,
      attempts: map['attempts'] as int? ?? 0,
      linkedStudyRequestId: map['linkedStudyRequestId'] as String?,
      createdAt: DateTime.tryParse(map['createdAt'] as String? ?? '') ??
          DateTime.now(),
    );
  }
}
