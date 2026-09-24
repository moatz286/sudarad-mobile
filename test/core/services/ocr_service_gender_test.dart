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
}
