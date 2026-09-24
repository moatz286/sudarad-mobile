import 'package:flutter_test/flutter_test.dart';
import 'package:sudarad_mobile/core/services/ocr_service.dart';

void main() {
  group('OcrService.extractGender', () {
    test('reads Arabic label with value on the same line', () {
      expect(OcrService.extractGender('الجنس: ذكر'), 'MALE');
      expect(OcrService.extractGender('الجنس: أنثى'), 'FEMALE');
    });

    test('reads the value from the line after the label', () {
      expect(OcrService.extractGender('الجنس\nأنثى'), 'FEMALE');
    });

    test('tolerates OCR dropping the hamza / swapping alef maqsura for ya', () {
      expect(OcrService.extractGender('الجنس انثى'), 'FEMALE');
      expect(OcrService.extractGender('الجنس انثي'), 'FEMALE');
      expect(OcrService.extractGender('الجنس أنثي'), 'FEMALE');
    });

    test('reads English Sex/Gender labels with M/F', () {
      expect(OcrService.extractGender('Sex / الجنس\nF'), 'FEMALE');
      expect(OcrService.extractGender('SEX: M'), 'MALE');
      expect(OcrService.extractGender('Gender: Female'), 'FEMALE');
    });

    test('does not read "تذكرة" (ticket) as male', () {
      expect(OcrService.extractGender('رقم التذكرة 12345'), isNull);
    });

    test('falls back to a standalone word without a label', () {
      expect(OcrService.extractGender('محمد أحمد\nذكر\n1990'), 'MALE');
    });
  });

  group('OcrService.extractGender — passport MRZ', () {
    // Sudanese passports print no legible "Sex"/"الجنس" label at all (per a
    // real device test — see ocr_service.dart's doc comment), so gender has
    // to come from the machine-readable zone's fixed-offset sex character
    // instead. These use a synthetic ICAO 9303 TD3 line 2 (structurally
    // identical to a real one, arbitrary digits) rather than a real
    // passport number.
    const restOfPage = 'THE REPUBLIC OF THE SUDAN\nP12345678\nJOHN DOE\n';
    const mrzLine1 = 'PCSDNDOE<<JOHN<<<<<<<<<<<<<<<<<<<<<<<<<<<<<';

    test('reads M from the MRZ even with no printed Sex label anywhere', () {
      const mrzLine2 = 'P123456780UTO9001019M3001019<<<<<<<<<<<<<<<4';
      expect(OcrService.extractGender('$restOfPage$mrzLine1\n$mrzLine2'), 'MALE');
    });

    test('reads F from the MRZ', () {
      const mrzLine2 = 'P123456780UTO9001019F3001019<<<<<<<<<<<<<<<4';
      expect(OcrService.extractGender('$restOfPage$mrzLine1\n$mrzLine2'), 'FEMALE');
    });

    test('MRZ takes priority over a conflicting printed label', () {
      // Shouldn't happen on a real document, but the MRZ is the more
      // reliable source when both are present.
      const mrzLine2 = 'P123456780UTO9001019M3001019<<<<<<<<<<<<<<<4';
      expect(OcrService.extractGender('الجنس: أنثى\n$mrzLine2'), 'MALE');
    });

    test('tolerates a stray space OCR inserted into the filler run', () {
      const mrzLine2 = 'P123456780UTO9001019M3001019<<<<<<<< <<<<<<<4';
      expect(OcrService.extractGender('$restOfPage$mrzLine1\n$mrzLine2'), 'MALE');
    });

    test('ignores an MRZ with sex left unspecified (<)', () {
      const mrzLine2 = 'P123456780UTO9001019<3001019<<<<<<<<<<<<<<<4';
      expect(OcrService.extractGender('$restOfPage$mrzLine1\n$mrzLine2'), isNull);
    });
  });
}
