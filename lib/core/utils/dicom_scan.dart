import 'dart:io';
import 'package:flutter/foundation.dart';
import 'dicom_tag_reader.dart';

/// One study's worth of DICOM files found under a single directory during a
/// filesystem scan (USB import or device .zip import), with tags read off
/// the first file for display/matching.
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
/// files by their parent directory (the scanner's per-study folder, or the
/// per-study folder inside an extracted .zip).
Future<List<UsbStudyGroup>> scanForDicomStudies(String rootPath) async {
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
