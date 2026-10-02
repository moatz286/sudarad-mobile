import 'dart:io';
import 'package:archive/archive_io.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';
import '../../../core/models/study_request.dart' show Modality;
import '../../../core/models/upload_item.dart';
import '../../../core/providers/upload_provider.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/dicom_scan.dart';
import '../../../core/widgets/dicom_study_group_list.dart';
import '../../../core/widgets/empty_view.dart';
import '../../../core/widgets/modality_picker.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../direct_receive/link_study_request_sheet.dart';

class _ExtractArgs {
  final String zipPath;
  final String outputPath;
  const _ExtractArgs(this.zipPath, this.outputPath);
}

/// Decodes and extracts the zip entirely inside a background isolate (via
/// [compute]) — both decoding a large archive and writing its files out are
/// too heavy to run on the UI isolate. extractArchiveToDisk already guards
/// against zip-slip (entries escaping outputPath) and validates symlinks.
Future<void> _extractZip(_ExtractArgs args) async {
  final bytes = await File(args.zipPath).readAsBytes();
  final archive = ZipDecoder().decodeBytes(bytes);
  await extractArchiveToDisk(archive, args.outputPath);
}

/// Technician-only: imports DICOM studies from a .zip archive picked from
/// the device's own storage (Downloads, a cloud-synced folder, etc.) rather
/// than a mounted USB drive — same DICOM-grouping/upload flow as
/// [UsbImportScreen], just sourced from an extracted archive instead of a
/// mounted volume.
class DeviceUploadScreen extends ConsumerStatefulWidget {
  const DeviceUploadScreen({super.key});

  @override
  ConsumerState<DeviceUploadScreen> createState() => _DeviceUploadScreenState();
}

class _DeviceUploadScreenState extends ConsumerState<DeviceUploadScreen> {
  bool _busy = false;
  List<UsbStudyGroup> _groups = [];
  final Set<String> _selected = {};
  String? _error;

  Future<void> _pickAndScan() async {
    final result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['zip'],
    );
    final zipPath = result.isEmpty ? null : result.single.path;
    if (zipPath == null) return;

    setState(() {
      _busy = true;
      _error = null;
      _groups = [];
      _selected.clear();
    });

    try {
      final tempRoot = await getTemporaryDirectory();
      // Not cleaned up after upload: queued UploadItems keep referencing
      // these paths until the upload service actually reads each file, which
      // can happen well after this screen is gone (see UploadService.run).
      // The OS temp dir is reclaimed independently over time, same tradeoff
      // as any other "extract then upload later" flow.
      final extractDir = Directory('${tempRoot.path}/device_upload_${DateTime.now().millisecondsSinceEpoch}');
      await extractDir.create(recursive: true);

      await compute(_extractZip, _ExtractArgs(zipPath, extractDir.path));
      final groups = await compute(scanForDicomStudies, extractDir.path);

      if (!mounted) return;
      setState(() {
        _groups = groups;
        _busy = false;
        if (groups.isEmpty) {
          _error = AppLocalizations.of(context)!.deviceUpload_noDicomFilesFound;
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = AppLocalizations.of(context)!.deviceUpload_extractFailed(e.toString());
        _busy = false;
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
    // Unlinked studies can't be uploaded: cancelling the sheet cancels the upload.
    if (requestId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.technicianUpload_linkRequired)),
      );
      return;
    }

    final item = UploadItem(
      id: const Uuid().v4(),
      studyInstanceUID: group.studyInstanceUID ?? const Uuid().v4(),
      filePaths: group.filePaths,
      patientName: group.patientName ?? l10n.usbImport_unknownPatient,
      modality: modality.toJson(),
      source: UploadSource.deviceUpload,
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
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: Text(l10n.deviceUpload_title)),
      // SafeArea: standalone pushed route (not inside RoleShell, which
      // already wraps its own body), so this screen's scrollable content
      // needs its own bottom inset to avoid a 3-button system nav bar on
      // edge-to-edge devices.
      body: SafeArea(child: ListView(
        padding: const EdgeInsets.all(AppTheme.spacing),
        children: [
          ElevatedButton.icon(
            onPressed: _busy ? null : _pickAndScan,
            icon: _busy
                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Icon(Icons.folder_zip_rounded),
            label: Text(_busy ? l10n.deviceUpload_extracting : l10n.deviceUpload_selectZip),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: const TextStyle(color: AppColors.danger)),
          ],
          const SizedBox(height: 20),
          if (_groups.isEmpty && !_busy && _error == null)
            EmptyView(
              icon: Icons.folder_zip_outlined,
              title: l10n.deviceUpload_noScanPerformedYet,
              subtitle: l10n.deviceUpload_noScanPerformedSubtitle,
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
      )),
    );
  }
}
