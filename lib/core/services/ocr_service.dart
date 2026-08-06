import 'dart:io';
import 'package:dio/dio.dart';
import '../api/dio_client.dart';

/// Server-side text recognition (Google Cloud Vision, via the backend's
/// `/ocr/extract-text` endpoint) for autofilling form fields from photos
/// (patient ID documents, referral/scan receipts). Cloud Vision is used
/// instead of on-device recognition because Sudanese national ID cards and
/// civil registration documents are predominantly Arabic-labeled, and
/// on-device ML Kit text recognition does not support Arabic script.
/// Results are heuristic best-guesses only — callers must always let the
/// user review/edit the prefilled value, never submit it silently.
class OcrService {
  static final Dio _dio = DioClient.instance.dio;

  static Future<String> recognizeText(File image) async {
    final formData = FormData.fromMap({
      'image': await MultipartFile.fromFile(image.path),
    });
    final response = await _dio.post('/ocr/extract-text', data: formData);
    final data = response.data['data'] ?? response.data;
    return (data['text'] as String?) ?? '';
  }

  /// Primary target: the "الرقم الوطني" (National Number) label on Sudanese
  /// national ID / civil registration documents, or its English variant
  /// "National No" on ID cards that print both. The number is usually on
  /// the same line as the label, occasionally on the next line.
  ///
  /// Falls back, in order, to: a standalone 14-digit run (the Sudanese
  /// national ID format) or a passport-style number (1-2 letters + 6-7
  /// digits) anywhere in the text; then tokens on lines mentioning
  /// "id"/"passport"/"no", preferring digit-bearing ones (real ID/passport
  /// numbers have digits; label words like "NATIONAL" in a "NATIONAL ID
  /// CARD" heading don't); then the longest alphanumeric token anywhere.
  static String? extractPatientId(String text) {
    final lines = text.split('\n');
    final labelPattern = RegExp(r'(الرقم\s*الوطني|national\s*no)', caseSensitive: false);
    // National No is sometimes printed as hyphen-grouped digits (e.g. a
    // passport's "119-6323-9656") rather than one unbroken run, so this
    // must span digit/hyphen/space groups, not just consecutive digits.
    final digitRun = RegExp(r'\d[\d\- ]{2,}\d');

    for (var i = 0; i < lines.length; i++) {
      if (!labelPattern.hasMatch(lines[i])) continue;
      final onLine = digitRun.allMatches(lines[i]).map((m) => m.group(0)!).toList();
      if (onLine.isNotEmpty) {
        onLine.sort((a, b) => b.length.compareTo(a.length));
        return onLine.first;
      }
      if (i + 1 < lines.length) {
        final onNext = digitRun.allMatches(lines[i + 1]).map((m) => m.group(0)!).toList();
        if (onNext.isNotEmpty) {
          onNext.sort((a, b) => b.length.compareTo(a.length));
          return onNext.first;
        }
      }
    }

    final nationalId = RegExp(r'\b\d{14}\b').firstMatch(text);
    if (nationalId != null) return nationalId.group(0);

    final passportNumber = RegExp(r'\b[A-Za-z]{1,2}\d{6,7}\b').firstMatch(text);
    if (passportNumber != null) return passportNumber.group(0);

    final tokenPattern = RegExp(r'[A-Za-z0-9\-]{5,}');
    final hasDigit = RegExp(r'\d');
    final fallbackLabelPattern = RegExp(r'\b(id|passport|no)\b', caseSensitive: false);

    final candidates = <String>[];
    for (final line in lines) {
      if (!fallbackLabelPattern.hasMatch(line)) continue;
      candidates.addAll(tokenPattern.allMatches(line).map((m) => m.group(0)!));
    }

    final withDigits = candidates.where((c) => hasDigit.hasMatch(c)).toList();
    final pool = withDigits.isNotEmpty ? withDigits : candidates;
    if (pool.isNotEmpty) {
      pool.sort((a, b) => b.length.compareTo(a.length));
      return pool.first;
    }

    final allMatches = tokenPattern.allMatches(text).map((m) => m.group(0)!).toList();
    if (allMatches.isEmpty) return null;
    allMatches.sort((a, b) => b.length.compareTo(a.length));
    return allMatches.first;
  }

  /// Passports print the holder's name in Latin (all-caps, e.g. "MUTAZ
  /// IYSAA ABDELRHMAN GABSHA"), which is far more reliable to detect than
  /// the Arabic label — so it's checked first, skipping boilerplate
  /// headers like "THE REPUBLIC OF THE SUDAN" that are also all-caps.
  /// Sudanese national ID / civil registration documents are Arabic-only,
  /// so this falls back to the "الاسم" (Name) label, explicitly
  /// distinguished from "اسم الوالدة" (Mother's name, a different field)
  /// and the "الاسم الكامل" section header (a label with no value on the
  /// same line, not an actual name).
  static String? extractName(String text) {
    final lines = text.split('\n');

    final capsNamePattern = RegExp(r'^[A-Z][A-Z\s]{4,}$');
    final boilerplate = RegExp(
      r'\b(REPUBLIC|MINISTRY|PASSPORT|SUDAN|POLICE|FORCES|CORPORATION|DIRECTORATE|REGISTRATION|GENERAL|CIVIL|INTERIOR|HEADQUARTERS)\b',
    );
    for (final line in lines) {
      final trimmed = line.trim();
      if (!capsNamePattern.hasMatch(trimmed) || boilerplate.hasMatch(trimmed)) continue;
      final words = trimmed.split(RegExp(r'\s+')).where((w) => w.length >= 2).toList();
      if (words.length >= 2) return trimmed;
    }

    final arabicOnly = RegExp(r'^[؀-ۿ\s]+$');
    for (final line in lines) {
      final trimmed = line.trim();
      if (!trimmed.startsWith('الاسم') || trimmed.startsWith('الاسم الكامل')) continue;
      final value = trimmed.replaceFirst('الاسم', '').trim();
      if (value.length >= 3 && arabicOnly.hasMatch(value)) return value;
    }

    return null;
  }

  /// Looks for "الجنس" (Gender) label and "ذكر" (Male) / "أنثى" (Female) on
  /// that line or the next, falling back to a standalone occurrence of
  /// either word anywhere in the text. Returns the same 'MALE'/'FEMALE'
  /// values the Gender dropdown uses.
  static String? extractGender(String text) {
    final lines = text.split('\n');

    for (var i = 0; i < lines.length; i++) {
      if (!lines[i].contains('الجنس')) continue;
      final nearby = lines[i] + (i + 1 < lines.length ? lines[i + 1] : '');
      if (nearby.contains('أنثى')) return 'FEMALE';
      if (nearby.contains('ذكر')) return 'MALE';
    }

    if (text.contains('أنثى')) return 'FEMALE';
    if (text.contains('ذكر')) return 'MALE';
    return null;
  }

  /// Computes age from a detected date of birth; null if none found or the
  /// result isn't a plausible age.
  static int? extractAge(String text) {
    final dob = extractDateOfBirth(text);
    if (dob == null) return null;
    final now = DateTime.now();
    var age = now.year - dob.year;
    if (now.month < dob.month || (now.month == dob.month && now.day < dob.day)) age--;
    return (age >= 0 && age < 130) ? age : null;
  }

  /// Prefers the "Date of Birth" English label (printed on passports
  /// alongside the Arabic one, and less prone to Arabic-OCR noise), falling
  /// back to a line mentioning "الميلاد" (birth) that isn't "مكان الميلاد"
  /// (place of birth, a different field).
  static DateTime? extractDateOfBirth(String text) {
    final lines = text.split('\n');
    final datePattern = RegExp(r'(\d{1,2})[-/](\d{1,2})[-/](\d{4})');

    DateTime? tryLines(bool Function(String) matchesLabel) {
      for (var i = 0; i < lines.length; i++) {
        if (!matchesLabel(lines[i])) continue;
        for (final line in [lines[i], if (i + 1 < lines.length) lines[i + 1]]) {
          final m = datePattern.firstMatch(line);
          if (m == null) continue;
          final day = int.tryParse(m.group(1)!);
          final month = int.tryParse(m.group(2)!);
          final year = int.tryParse(m.group(3)!);
          if (day == null || month == null || year == null) continue;
          if (month < 1 || month > 12 || day < 1 || day > 31) continue;
          try {
            return DateTime(year, month, day);
          } catch (_) {
            continue;
          }
        }
      }
      return null;
    }

    return tryLines((l) => RegExp(r'date\s*of\s*birth', caseSensitive: false).hasMatch(l)) ??
        tryLines((l) => l.contains('الميلاد') && !l.contains('مكان'));
  }

  /// Looks for the largest currency-like number in the text (receipts are
  /// usually dominated by a single total), preferring numbers near "SDG",
  /// "price", "cost", or "total".
  static num? extractPrice(String text) {
    final numberPattern = RegExp(r'\d[\d,]*(\.\d{1,2})?');
    final keywordPattern = RegExp(r'(sdg|price|cost|total)', caseSensitive: false);

    num? bestNearKeyword;
    num? bestOverall;

    for (final line in text.split('\n')) {
      final hasKeyword = keywordPattern.hasMatch(line);
      for (final match in numberPattern.allMatches(line)) {
        final value = num.tryParse(match.group(0)!.replaceAll(',', ''));
        if (value == null || value <= 0) continue;
        if (bestOverall == null || value > bestOverall) bestOverall = value;
        if (hasKeyword && (bestNearKeyword == null || value > bestNearKeyword)) {
          bestNearKeyword = value;
        }
      }
    }

    return bestNearKeyword ?? bestOverall;
  }
}
