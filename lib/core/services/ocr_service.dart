import 'dart:io';
import 'package:dio/dio.dart';
import 'package:google_mlkit_barcode_scanning/google_mlkit_barcode_scanning.dart';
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

  /// Uploads [image] to the backend's Cloud Vision proxy and returns the
  /// recognized text with any Arabic-Indic/Persian digits normalized to
  /// ASCII (see [_normalizeDigits]) so downstream `extract*` regexes can
  /// assume plain 0-9 digits.
  static Future<String> recognizeText(File image) async {
    final formData = FormData.fromMap({
      'image': await MultipartFile.fromFile(image.path),
    });
    final response = await _dio.post('/ocr/extract-text', data: formData);
    final data = response.data['data'] ?? response.data;
    return _normalizeDigits((data['text'] as String?) ?? '');
  }

  /// Converts Arabic text to an English (Latin-script) spelling via the
  /// backend's Cloud Translation romanization endpoint — a phonetic
  /// transliteration, not a translation (translating a proper noun like a
  /// person's name would try to translate its dictionary meaning instead
  /// of how it sounds). Used for the Patient Name field on national ID /
  /// civil registration documents, which print names in Arabic only,
  /// unlike passports which also print a Latin name directly.
  static Future<String> romanizeText(String text) async {
    final response = await _dio.post('/ocr/romanize', data: {'text': text});
    final data = response.data['data'] ?? response.data;
    final romanized = (data['romanizedText'] as String?) ?? text;
    // Cloud Translation returns an all-lowercase phonetic transliteration
    // (e.g. "muetazz eisaa"); title-case it since this fills a Name field.
    return romanized
        .split(' ')
        .map((w) => w.isEmpty ? w : w[0].toUpperCase() + w.substring(1))
        .join(' ');
  }

  static final _arabicScript = RegExp(r'[؀-ۿ]');

  /// Whether [text] contains any Arabic-script characters — used to decide
  /// whether an extracted name needs romanizing before it's usable as a
  /// Latin-script Patient Name.
  static bool isArabicText(String text) => _arabicScript.hasMatch(text);

  /// Many Sudanese documents (receipts especially) print numbers in
  /// Arabic-Indic numerals (٠١٢٣٤٥٦٧٨٩) rather than Western digits. All the
  /// extraction regexes below assume ASCII digits, and `num.tryParse` can't
  /// read Arabic-Indic numerals at all, so this normalizes both Arabic-Indic
  /// and the Persian/Urdu variant (۰۱۲۳۴۵۶۷۸۹) to 0-9 immediately on
  /// receipt, before any field extraction runs.
  static String _normalizeDigits(String text) {
    const easternArabic = '٠١٢٣٤٥٦٧٨٩';
    const persian = '۰۱۲۳۴۵۶۷۸۹';
    final buffer = StringBuffer();
    for (final unit in text.codeUnits) {
      final ch = String.fromCharCode(unit);
      final eastIndex = easternArabic.indexOf(ch);
      if (eastIndex != -1) {
        buffer.write(eastIndex);
        continue;
      }
      final persianIndex = persian.indexOf(ch);
      if (persianIndex != -1) {
        buffer.write(persianIndex);
        continue;
      }
      buffer.write(ch);
    }
    return buffer.toString();
  }

  /// Sudanese national ID / civil registration documents carry a QR code
  /// encoding the National Number as a plain digit string (confirmed
  /// against a real document: QR payload "11963239656" for a printed
  /// "119-6323-9656"). This is on-device (no Arabic-OCR concerns — it's a
  /// barcode, not text) and, when present and scannable, far more reliable
  /// than OCR: it isn't affected by the bidirectional-text reordering or
  /// blur/rotation issues that can garble the printed number. Tried before
  /// falling back to [extractPatientId] on the OCR'd text.
  static Future<String?> scanQrCode(File image) async {
    final scanner = BarcodeScanner(formats: [BarcodeFormat.qrCode]);
    try {
      final barcodes = await scanner.processImage(InputImage.fromFile(image));
      for (final barcode in barcodes) {
        final value = barcode.rawValue?.trim();
        if (value != null && value.isNotEmpty) return value;
      }
      return null;
    } catch (_) {
      return null;
    } finally {
      await scanner.close();
    }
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

  /// Passports print the Sex field only inside the machine-readable zone
  /// (MRZ) — the two 44-character lines of A-Z/0-9/`<` at the bottom of the
  /// photo page (ICAO 9303 TD3 format) — not as a legible printed label.
  /// Confirmed against a real Sudanese passport: its OCR'd text had no
  /// readable "Sex"/"الجنس" label anywhere (too small/stylized for Cloud
  /// Vision), while the MRZ's second line came through perfectly, e.g.
  /// `P090123158SDN9506170M3202160<<<<<<<<<<<<<<<8`. That line's fixed
  /// layout is: 9-char document number, 1 check digit, 3-letter
  /// nationality, 6-digit DOB, 1 check digit, **1-char sex (M/F/`<`)**,
  /// 6-digit expiry, 1 check digit, 14-char personal number, 2 more check
  /// digits — so the sex character always sits at a fixed offset (index 20)
  /// regardless of the document's language or which fields it labels.
  static final RegExp _mrzLine2 = RegExp(
    r'[A-Z0-9<]{9}\d[A-Z<]{3}\d{6}\d[MF<]\d{6}\d[A-Z0-9<]{14}[A-Z0-9<]\d',
  );

  static String? _extractGenderFromMrz(String text) {
    for (final rawLine in text.split('\n')) {
      // OCR occasionally inserts a stray space into the MRZ's long run of
      // `<` filler characters; stripping spaces before matching tolerates
      // that without loosening the fixed-width check itself.
      final line = rawLine.replaceAll(' ', '').toUpperCase();
      final match = _mrzLine2.firstMatch(line);
      if (match == null) continue;
      final sex = match.group(0)![20];
      if (sex == 'M') return 'MALE';
      if (sex == 'F') return 'FEMALE';
      // sex == '<' means the document doesn't specify one — keep scanning
      // in case another line (unlikely) has a real MRZ with a value.
    }
    return null;
  }

  /// Looks for the "الجنس" (Gender) label — or "Sex"/"Gender" on documents
  /// that also print English — and reads "ذكر" (Male) / "أنثى" (Female) or
  /// M/F/Male/Female on that line or the next, falling back to a standalone
  /// occurrence of either Arabic word anywhere in the text. Cloud Vision
  /// often drops the hamza (انثى) or reads the final alef maqsura as a ya
  /// (انثي/أنثي), so Arabic text is normalized before matching. This is the
  /// fallback for documents without an MRZ (national ID / civil
  /// registration cards) — [extractGender] tries [_extractGenderFromMrz]
  /// first since it's far more reliable when a passport's MRZ is present.
  /// Returns the same 'MALE'/'FEMALE' values the Gender dropdown uses.
  static String? _extractGenderFromLabel(String text) {
    final normalized = text
        .replaceAll(RegExp('[أإآ]'), 'ا')
        .replaceAll('ى', 'ي');
    final lines = normalized.split('\n');
    final female = RegExp(r'(^|[^؀-ۿ])انثي($|[^؀-ۿ])');
    // Word-bounded so "تذكرة" (ticket) / "مذكرة" don't read as male.
    final male = RegExp(r'(^|[^؀-ۿ])ذكر($|[^؀-ۿ])');
    final label = RegExp(r'(الجنس|\bsex\b|\bgender\b)', caseSensitive: false);
    final latinFemale = RegExp(r'\b(f|female)\b', caseSensitive: false);
    final latinMale = RegExp(r'\b(m|male)\b', caseSensitive: false);

    for (var i = 0; i < lines.length; i++) {
      if (!label.hasMatch(lines[i])) continue;
      final nearby = '${lines[i]} ${i + 1 < lines.length ? lines[i + 1] : ''}';
      if (female.hasMatch(nearby)) return 'FEMALE';
      if (male.hasMatch(nearby)) return 'MALE';
      final withoutLabel = nearby.replaceAll(label, ' ');
      if (latinFemale.hasMatch(withoutLabel)) return 'FEMALE';
      if (latinMale.hasMatch(withoutLabel)) return 'MALE';
    }

    if (female.hasMatch(normalized)) return 'FEMALE';
    if (male.hasMatch(normalized)) return 'MALE';
    return null;
  }

  /// Best-guess gender for the Gender dropdown: tries the passport MRZ
  /// first (see [_extractGenderFromMrz]), falling back to a printed
  /// Arabic/English label (see [_extractGenderFromLabel]) for documents
  /// without one.
  static String? extractGender(String text) {
    return _extractGenderFromMrz(text) ?? _extractGenderFromLabel(text);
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
  /// "price", "cost", "total", or their Arabic equivalents ("السعر",
  /// "المبلغ", "الإجمالي"/"المجموع", "التكلفة", "الرسوم", "المطلوب" [amount
  /// due], "جنيه" — Sudanese receipts are as likely to be Arabic-labeled as
  /// English). Numbers above [_maxPlausiblePrice] are excluded entirely —
  /// receipts also contain phone numbers, which as one unbroken digit run
  /// (e.g. a 10-digit "0962937910") would otherwise dwarf any real price
  /// and win the "largest number" fallback.
  static const _maxPlausiblePrice = 10000000;

  static num? extractPrice(String text) {
    final numberPattern = RegExp(r'\d[\d,]*(\.\d{1,2})?');
    final keywordPattern = RegExp(
      r'(sdg|price|cost|total|سعر|مبلغ|اجمالي|إجمالي|مجموع|تكلفة|رسوم|مطلوب|جنيه)',
      caseSensitive: false,
    );

    num? bestNearKeyword;
    num? bestOverall;

    for (final line in text.split('\n')) {
      final hasKeyword = keywordPattern.hasMatch(line);
      for (final match in numberPattern.allMatches(line)) {
        final value = num.tryParse(match.group(0)!.replaceAll(',', ''));
        if (value == null || value <= 0 || value > _maxPlausiblePrice) continue;
        if (bestOverall == null || value > bestOverall) bestOverall = value;
        if (hasKeyword && (bestNearKeyword == null || value > bestNearKeyword)) {
          bestNearKeyword = value;
        }
      }
    }

    return bestNearKeyword ?? bestOverall;
  }
}
