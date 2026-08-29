import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../../../core/models/study_request.dart' show Modality;
import '../../../core/models/upload_item.dart';
import '../../../core/providers/upload_provider.dart';
import '../../../core/services/permission_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/dicom_tag_reader.dart';
import '../../../core/widgets/empty_view.dart';
import '../../../core/widgets/modality_picker.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../direct_receive/link_study_request_sheet.dart';

/// One study's worth of DICOM files found under a single directory during
/// a USB scan, with tags read off the first file for display/matching.
class UsbStudyGroup {
  final String directoryPath;
  final List<String> filePaths;
  final String? patientName;
  final String? modality;
  final String? studyInstanceUID;

  UsbStudyGroup({
    required this.directoryPath,
    required this.filePaths,
    this.patientName,
    this.modality,
    this.studyInstanceUID,
  });
}

/// Scans [rootPath] recursively for DICOM files, entirely inside a
/// background isolate (spawned once via [compute] from the UI), grouping
/// files by their parent directory (the scanner's per-study folder).
Future<List<UsbStudyGroup>> _scanForDicomStudies(String rootPath) async {
  final groups = <String, List<String>>{};
  final root = Directory(rootPath);
  if (!root.existsSync()) return [];

  await for (final entity in root.list(recursive: true, followLinks: false)) {
    if (entity is! File) continue;
    final lower = entity.path.toLowerCase();
    final looksLikeDcm = lower.endsWith('.dcm') || lower.endsWith('.dicom') || await _hasDicomMagic(entity);
    if (!looksLikeDcm) continue;
    final dir = entity.parent.path;
    groups.putIfAbsent(dir, () => []).add(entity.path);
  }

  final result = <UsbStudyGroup>[];
  for (final entry in groups.entries) {
    DicomTags? tags;
    if (entry.value.isNotEmpty) {
      tags = readDicomTagsSync(entry.value.first);
    }
    result.add(UsbStudyGroup(
      directoryPath: entry.key,
      filePaths: entry.value,
      patientName: tags?.patientName,
      modality: tags?.modality,
      studyInstanceUID: tags?.studyInstanceUID,
    ));
  }
  return result;
}

Future<bool> _hasDicomMagic(File file) async {
  try {
    final raf = await file.open();
    try {
      final header = await raf.read(132);
      if (header.length < 132) return false;
      return String.fromCharCodes(header.sublist(128, 132)) == 'DICM';
    } finally {
      await raf.close();
    }
  } catch (_) {
    return false;
  }
}

/// Technician-only: imports DICOM studies from a USB drive/OTG storage
/// (mounted external storage, not the DICOM listener/network path) —
/// scans for DICOM files, groups them by folder into [UsbStudyGroup]s, lets
/// the technician pick which to import, and queues them for upload.
class UsbImportScreen extends ConsumerStatefulWidget {
  const UsbImportScreen({super.key});

  @override
  ConsumerState<UsbImportScreen> createState() => _UsbImportScreenState();
}

class _UsbImportScreenState extends ConsumerState<UsbImportScreen> with WidgetsBindingObserver {
  bool _scanning = false;
  List<UsbStudyGroup> _groups = [];
  final Set<String> _selected = {};
  String? _error;

  // MANAGE_EXTERNAL_STORAGE can't be granted via a normal runtime dialog on
  // Android 11+ — requesting it sends the user to a system Settings screen,
  // and the request Future resolves immediately (as "denied"), before the
  // user has actually toggled anything there. So a single denied result
  // right after that redirect doesn't mean the user refused — it means
  // we're mid-redirect. This flag defers the "permission required" error
  // until the app resumes and we can re-check the real status, and
  // auto-retries the scan if it was actually granted in the meantime.
  bool _awaitingPermissionFromSettings = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _awaitingPermissionFromSettings) {
      _awaitingPermissionFromSettings = false;
      _scan();
    }
  }

  Future<List<String>> _listVolumes() async {
    final storage = Directory('/storage');
    if (!storage.existsSync()) return [];
    final volumes = <String>[];
    for (final entity in storage.listSync()) {
      if (entity is! Directory) continue;
      final name = entity.path.split('/').last;
      // "emulated" and "self" are internal-storage paths, not removable
      // media. "sdcard0" is a legacy pre-Android-4.4 compatibility symlink
      // still present on many devices for apps hardcoding that path — it's
      // never a distinct volume (real internal storage is under
      // /storage/emulated/0) and modern Android's FUSE layer denies direct
      // directory listing on it (EACCES) even with storage permission
      // granted, so scanning it always throws.
      if (name == 'emulated' || name == 'self' || name == 'sdcard0') continue;
      volumes.add(entity.path);
    }
    return volumes;
  }

  Future<void> _scan() async {
    final alreadyGranted = await PermissionService.isStorageGranted();
    final granted = alreadyGranted || await PermissionService.ensureStorage();
    if (!granted) {
      // ensureStorage() just triggered a redirect to the system "All files
      // access" settings screen rather than a real denial — wait for the
      // user to come back instead of showing a dead-end error.
      if (!alreadyGranted) {
        _awaitingPermissionFromSettings = true;
        if (mounted) {
          setState(() => _error = AppLocalizations.of(context)!.usbImport_permissionMessage);
        }
      }
      return;
    }
    setState(() {
      _scanning = true;
      _error = null;
      _groups = [];
      _selected.clear();
    });
    try {
      final volumes = await _listVolumes();
      if (volumes.isEmpty) {
        if (mounted) {
          setState(() {
            _error = AppLocalizations.of(context)!.usbImport_noUsbDriveDetected;
            _scanning = false;
          });
        }
        return;
      }
      // Scanned per-volume, independently — one inaccessible/unreadable
      // volume (e.g. a device-specific path the OS denies for reasons
      // unrelated to the storage permission) shouldn't hide DICOM files
      // found on another volume that scanned fine.
      final allGroups = <UsbStudyGroup>[];
      final volumeErrors = <String>[];
      for (final volume in volumes) {
        try {
          final groups = await compute(_scanForDicomStudies, volume);
          allGroups.addAll(groups);
        } catch (e) {
          volumeErrors.add('$volume: $e');
        }
      }
      if (!mounted) return;
      setState(() {
        _groups = allGroups;
        _scanning = false;
        if (allGroups.isEmpty && volumeErrors.isNotEmpty) {
          _error = AppLocalizations.of(context)!.usbImport_scanFailed(volumeErrors.first);
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = AppLocalizations.of(context)!.usbImport_scanFailed(e.toString());
        _scanning = false;
      });
    }
  }

  Future<void> _uploadGroup(UsbStudyGroup group) async {
    final backendModality = group.modality != null ? Modality.fromDicomTag(group.modality!) : null;
    if (backendModality == null) {
      final picked = await promptModality(context);
      if (picked == null) return;
      await _queueUpload(group, picked);
    } else {
      await _queueUpload(group, backendModality);
    }
  }

  Future<void> _queueUpload(UsbStudyGroup group, Modality modality) async {
    final requestId = await showLinkStudyRequestSheet(context);
    if (!mounted) return;
    final l10n = AppLocalizations.of(context)!;

    final item = UploadItem(
      id: const Uuid().v4(),
      studyInstanceUID: group.studyInstanceUID ?? const Uuid().v4(),
      filePaths: group.filePaths,
      patientName: group.patientName ?? l10n.usbImport_unknownPatient,
      modality: modality.toJson(),
      source: UploadSource.usbImport,
      linkedStudyRequestId: requestId,
    );
    ref.read(uploadQueueProvider.notifier).enqueue(item);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(l10n.usbImport_queuedFilesForUpload(group.filePaths.length))),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return ListView(
      padding: const EdgeInsets.all(AppTheme.spacing),
      children: [
        ElevatedButton.icon(
          onPressed: _scanning ? null : _scan,
          icon: _scanning
              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              : const Icon(Icons.usb_rounded),
          label: Text(_scanning ? l10n.usbImport_scanning : l10n.usbImport_scanForDicomFiles),
        ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          Text(_error!, style: const TextStyle(color: AppColors.danger)),
        ],
        const SizedBox(height: 20),
        if (_groups.isEmpty && !_scanning && _error == null)
          EmptyView(
            icon: Icons.sd_storage_outlined,
            title: l10n.usbImport_noScanPerformedYet,
            subtitle: l10n.usbImport_noScanPerformedSubtitle,
          )
        else
          ..._groups.map((group) {
            final selected = _selected.contains(group.directoryPath);
            return Padding(
              padding: const EdgeInsets.only(bottom: AppTheme.gap),
              child: Container(
                padding: const EdgeInsets.all(AppTheme.spacing),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(AppTheme.cardRadius),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  children: [
                    Checkbox(
                      value: selected,
                      onChanged: (v) => setState(() {
                        if (v == true) {
                          _selected.add(group.directoryPath);
                        } else {
                          _selected.remove(group.directoryPath);
                        }
                      }),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            group.patientName ?? group.directoryPath.split('/').last,
                            style: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 2),
                          Text(
                              group.modality != null
                                  ? l10n.usbImport_filesCountWithModality(group.filePaths.length, group.modality!)
                                  : l10n.usbImport_filesCount(group.filePaths.length),
                              style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed: () => _uploadGroup(group),
                      child: Text(l10n.usbImport_upload),
                    ),
                  ],
                ),
              ),
            );
          }),
        if (_groups.isNotEmpty) ...[
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: _selected.isEmpty
                ? null
                : () async {
                    final toUpload = _groups.where((g) => _selected.contains(g.directoryPath)).toList();
                    for (final g in toUpload) {
                      await _uploadGroup(g);
                    }
                  },
            child: Text(l10n.usbImport_uploadSelectedCount(_selected.length)),
          ),
        ],
      ],
    );
  }
}
