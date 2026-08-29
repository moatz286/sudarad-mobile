import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';

/// A handful of DICOM tags this app needs to read off-device, before any
/// bytes reach the backend (for grouping/auto-fill in the USB import screen
/// and best-effort auto-match after a direct DICOM receive).
class DicomTags {
  final String? studyInstanceUID;
  final String? patientId;
  final String? patientName;
  final String? modality;
  final String? accessionNumber;

  const DicomTags({
    this.studyInstanceUID,
    this.patientId,
    this.patientName,
    this.modality,
    this.accessionNumber,
  });
}

const String _implicitVrLittleEndian = '1.2.840.10008.1.2';
const String _explicitVrLittleEndian = '1.2.840.10008.1.2.1';

const _tagStudyInstanceUID = 0x0020000D;
const _tagPatientId = 0x00100020;
const _tagPatientName = 0x00100010;
const _tagModality = 0x00080060;
const _tagAccessionNumber = 0x00080050;
const _tagTransferSyntaxUID = 0x00020010;
const _tagPixelData = 0x7FE00010;

/// Returns true if [filePath] looks like a DICOM file: either it has a
/// `.dcm`/`.dicom` extension, or the "DICM" magic bytes are present at
/// offset 128 (the standard 128-byte preamble).
Future<bool> looksLikeDicom(String filePath) async {
  final lower = filePath.toLowerCase();
  if (lower.endsWith('.dcm') || lower.endsWith('.dicom')) return true;
  try {
    final file = File(filePath);
    final raf = await file.open();
    try {
      final header = await raf.read(132);
      if (header.length < 132) return false;
      final magic = ascii.decode(header.sublist(128, 132), allowInvalid: true);
      return magic == 'DICM';
    } finally {
      await raf.close();
    }
  } catch (_) {
    return false;
  }
}

/// Reads a handful of DICOM tags from [filePath]. Runs in a background
/// isolate via [compute] so file/byte parsing never blocks the UI thread.
Future<DicomTags> readDicomTags(String filePath) {
  return compute(readDicomTagsSync, filePath);
}

/// Synchronous variant for callers that are already running inside a
/// background isolate (e.g. a USB-import directory scan driven by a single
/// top-level [compute] call) and want to avoid spawning a nested isolate
/// per file.
/// Hand-rolled minimal DICOM parser (no full DICOM library dependency):
/// verifies the 128-byte preamble + "DICM" magic, reads the File Meta group
/// (0002,xxxx, always Explicit VR Little Endian) just far enough to learn
/// the dataset's actual transfer syntax, then walks the main dataset
/// picking out only the handful of tags in [wanted] — stopping as soon as
/// they're all found or pixel data is reached, so it never touches the
/// (potentially huge) image bytes. Any parse failure (truncated/corrupt
/// file, unexpected structure) is swallowed and returns an empty
/// [DicomTags] rather than throwing, since this is a best-effort
/// auto-fill/auto-match aid, not a correctness-critical path.
DicomTags readDicomTagsSync(String filePath) {
  try {
    final bytes = File(filePath).readAsBytesSync();
    if (bytes.length < 132) return const DicomTags();

    final magic = ascii.decode(bytes.sublist(128, 132), allowInvalid: true);
    if (magic != 'DICM') return const DicomTags();

    final data = ByteData.sublistView(bytes);
    var offset = 132;

    // --- File Meta group (0002,xxxx) is always Explicit VR Little Endian ---
    String transferSyntax = _explicitVrLittleEndian;
    final metaValues = <int, String>{};

    while (offset < bytes.length - 8) {
      final group = data.getUint16(offset, Endian.little);
      if (group != 0x0002) break;
      final element = data.getUint16(offset + 2, Endian.little);
      final tag = (group << 16) | element;
      final vr = ascii.decode(bytes.sublist(offset + 4, offset + 6));
      int valueOffset;
      int valueLength;
      if (_isLongVr(vr)) {
        valueLength = data.getUint32(offset + 8, Endian.little);
        valueOffset = offset + 12;
      } else {
        valueLength = data.getUint16(offset + 6, Endian.little);
        valueOffset = offset + 8;
      }
      if (valueOffset + valueLength > bytes.length) break;

      if (tag == _tagTransferSyntaxUID) {
        transferSyntax = _cleanString(
            ascii.decode(bytes.sublist(valueOffset, valueOffset + valueLength), allowInvalid: true));
      }
      metaValues[tag] = '';
      offset = valueOffset + valueLength;
    }

    final implicit = transferSyntax == _implicitVrLittleEndian;
    final result = <int, String>{};
    const wanted = {
      _tagStudyInstanceUID,
      _tagPatientId,
      _tagPatientName,
      _tagModality,
      _tagAccessionNumber,
    };

    while (offset < bytes.length - 8 && result.length < wanted.length) {
      final group = data.getUint16(offset, Endian.little);
      final element = data.getUint16(offset + 2, Endian.little);
      final tag = (group << 16) | element;

      int valueOffset;
      int valueLength;
      String vr = '';

      if (implicit) {
        valueLength = data.getUint32(offset + 4, Endian.little);
        valueOffset = offset + 8;
      } else {
        vr = ascii.decode(bytes.sublist(offset + 4, offset + 6));
        if (_isLongVr(vr)) {
          valueLength = data.getUint32(offset + 8, Endian.little);
          valueOffset = offset + 12;
        } else {
          valueLength = data.getUint16(offset + 6, Endian.little);
          valueOffset = offset + 8;
        }
      }

      if (tag == _tagPixelData || valueLength == 0xFFFFFFFF) break;
      if (valueOffset + valueLength > bytes.length || valueLength < 0) break;

      if (wanted.contains(tag)) {
        final raw = bytes.sublist(valueOffset, valueOffset + valueLength);
        result[tag] = _cleanString(latin1.decode(raw, allowInvalid: true));
      }

      offset = valueOffset + valueLength;
    }

    return DicomTags(
      studyInstanceUID: result[_tagStudyInstanceUID],
      patientId: result[_tagPatientId],
      patientName: result[_tagPatientName]?.replaceAll('^', ' ').trim(),
      modality: result[_tagModality],
      accessionNumber: result[_tagAccessionNumber],
    );
  } catch (_) {
    return const DicomTags();
  }
}

/// Whether [vr] (an Explicit VR two-letter code) uses the 4-byte length
/// field + 2 reserved bytes layout, rather than the short 2-byte length.
bool _isLongVr(String vr) {
  const longVrs = {'OB', 'OW', 'OF', 'SQ', 'UT', 'UN', 'OD', 'OL', 'UC', 'UR'};
  return longVrs.contains(vr);
}

/// Strips DICOM's null-padding (values are padded to an even byte length)
/// and surrounding whitespace.
String _cleanString(String s) => s.replaceAll('\x00', '').trim();
