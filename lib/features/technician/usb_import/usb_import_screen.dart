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
import '../direct_receive/link_study_request_sheet.dart';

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

class UsbImportScreen extends ConsumerStatefulWidget {
  const UsbImportScreen({super.key});

  @override
  ConsumerState<UsbImportScreen> createState() => _UsbImportScreenState();
}

class _UsbImportScreenState extends ConsumerState<UsbImportScreen> {
  bool _scanning = false;
  List<UsbStudyGroup> _groups = [];
  final Set<String> _selected = {};
  String? _error;

  Future<List<String>> _listVolumes() async {
    final storage = Directory('/storage');
    if (!storage.existsSync()) return [];
    final volumes = <String>[];
    for (final entity in storage.listSync()) {
      if (entity is Directory && !entity.path.contains('emulated') && !entity.path.endsWith('/self')) {
        volumes.add(entity.path);
      }
    }
    return volumes;
  }

  Future<void> _scan() async {
    final granted = await PermissionService.ensureStorage();
    if (!granted) {
      setState(() => _error = 'Storage permission is required to scan the USB drive');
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
        setState(() {
          _error = 'No USB drive detected. Connect a USB OTG drive and try again.';
          _scanning = false;
        });
        return;
      }
      final allGroups = <UsbStudyGroup>[];
      for (final volume in volumes) {
        final groups = await compute(_scanForDicomStudies, volume);
        allGroups.addAll(groups);
      }
      setState(() {
        _groups = allGroups;
        _scanning = false;
      });
    } catch (e) {
      setState(() {
        _error = 'Scan failed: $e';
        _scanning = false;
      });
    }
  }

  Future<void> _uploadGroup(UsbStudyGroup group) async {
    final backendModality = group.modality != null ? Modality.fromDicomTag(group.modality!) : null;
    if (backendModality == null) {
      final picked = await _promptModality();
      if (picked == null) return;
      await _queueUpload(group, picked);
    } else {
      await _queueUpload(group, backendModality);
    }
  }

  Future<Modality?> _promptModality() {
    return showDialog<Modality>(
      context: context,
      builder: (context) => SimpleDialog(
        backgroundColor: AppColors.surface,
        title: const Text('Select modality', style: TextStyle(color: AppColors.textPrimary)),
        children: Modality.values
            .map((m) => SimpleDialogOption(
                  onPressed: () => Navigator.of(context).pop(m),
                  child: Text(m.label, style: const TextStyle(color: AppColors.textPrimary)),
                ))
            .toList(),
      ),
    );
  }

  Future<void> _queueUpload(UsbStudyGroup group, Modality modality) async {
    final requestId = await showLinkStudyRequestSheet(context);

    final item = UploadItem(
      id: const Uuid().v4(),
      studyInstanceUID: group.studyInstanceUID ?? const Uuid().v4(),
      filePaths: group.filePaths,
      patientName: group.patientName ?? 'Unknown',
      modality: modality.toJson(),
      source: UploadSource.usbImport,
      linkedStudyRequestId: requestId,
    );
    ref.read(uploadQueueProvider.notifier).enqueue(item);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Queued ${group.filePaths.length} files for upload')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(AppTheme.spacing),
      children: [
        ElevatedButton.icon(
          onPressed: _scanning ? null : _scan,
          icon: _scanning
              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              : const Icon(Icons.usb_rounded),
          label: Text(_scanning ? 'Scanning...' : 'Scan for DICOM files'),
        ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          Text(_error!, style: const TextStyle(color: AppColors.danger)),
        ],
        const SizedBox(height: 20),
        if (_groups.isEmpty && !_scanning && _error == null)
          const EmptyView(
            icon: Icons.sd_storage_outlined,
            title: 'No scan performed yet',
            subtitle: 'Connect a USB OTG drive with DICOM files and tap Scan',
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
                          Text('${group.filePaths.length} files${group.modality != null ? ' · ${group.modality}' : ''}',
                              style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed: () => _uploadGroup(group),
                      child: const Text('Upload'),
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
            child: Text('Upload selected (${_selected.length})'),
          ),
        ],
      ],
    );
  }
}
