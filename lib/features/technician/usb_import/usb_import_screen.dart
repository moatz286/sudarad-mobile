import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';
import '../../../core/models/study_request.dart' show Modality;
import '../../../core/models/upload_item.dart';
import '../../../core/providers/upload_provider.dart';
import '../../../core/services/permission_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/dicom_scan.dart';
import '../../../core/widgets/dicom_study_group_list.dart';
import '../../../core/widgets/empty_view.dart';
import '../../../core/widgets/modality_picker.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../direct_receive/link_study_request_sheet.dart';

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

  /// Enumerates mounted external-storage volumes (SD card, USB OTG) without
  /// listing `/storage/` itself. Listing that mount-point root directly
  /// throws EACCES on many Android/OEM builds even with
  /// MANAGE_EXTERNAL_STORAGE granted — it's a listing restriction on that
  /// specific path, separate from content access under it. Instead, ask
  /// Android for each volume's app-scoped directory (which never needs the
  /// "all files" permission to enumerate) and strip the app-scoped suffix
  /// to recover each volume's real root, which content access does work for.
  Future<List<String>> _listVolumes() async {
    final appScopedDirs = await getExternalStorageDirectories();
    if (appScopedDirs == null) return [];
    const marker = '/Android/data/';
    final volumes = <String>[];
    for (final dir in appScopedDirs) {
      final idx = dir.path.indexOf(marker);
      if (idx == -1) continue;
      final root = dir.path.substring(0, idx);
      // Internal storage isn't removable media — USB import only cares
      // about SD cards / USB OTG drives.
      if (root.contains('/storage/emulated/')) continue;
      volumes.add(root);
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
          final groups = await compute(scanForDicomStudies, volume);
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
          DicomStudyGroupList(
            groups: _groups,
            selected: _selected,
            onToggleSelected: (path) => setState(() {
              if (_selected.contains(path)) {
                _selected.remove(path);
              } else {
                _selected.add(path);
              }
            }),
            onUpload: _uploadGroup,
            onUploadSelected: () async {
              final toUpload = _groups.where((g) => _selected.contains(g.directoryPath)).toList();
              for (final g in toUpload) {
                await _uploadGroup(g);
              }
            },
          ),
      ],
    );
  }
}
