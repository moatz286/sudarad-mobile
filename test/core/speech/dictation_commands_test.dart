import 'package:flutter_test/flutter_test.dart';
import 'package:sudarad_mobile/core/speech/dictation_commands.dart';

String en(String s) => DictationCommands.format(s, 'en_US');
String ar(String s) => DictationCommands.format(s, 'ar_SA');

void main() {
  group('English', () {
    test('turns spoken punctuation into symbols and tidies spacing', () {
      expect(en('no focal lesion full stop'), 'No focal lesion.');
      expect(en('liver comma spleen and kidneys are normal'),
          'Liver, spleen and kidneys are normal');
      expect(en('is there a mass question mark'), 'Is there a mass?');
      expect(en('mild effusion semicolon no mass'), 'Mild effusion; no mass');
    });

    test('handles new line and new paragraph, capitalising what follows', () {
      expect(en('first line new line second line'), 'First line\nSecond line');
      expect(en('one full stop new paragraph two'), 'One.\n\nTwo');
    });

    test('is case-insensitive and tolerant of extra whitespace', () {
      expect(en('Normal   FULL   STOP'), 'Normal.');
    });

    test('only matches whole words', () {
      expect(en('commas are fine'), 'Commas are fine');
      expect(en('semicolon'), ';');
      expect(en('semi colon'), ';');
    });

    test('does not treat ordinary report words ("period", "colon") as commands', () {
      expect(en('in the neonatal period'), 'In the neonatal period');
      expect(en('thickening of the sigmoid colon'), 'Thickening of the sigmoid colon');
    });

    test('leaves text without commands alone (apart from the leading capital)', () {
      expect(en('there is a 3.5 cm nodule'), 'There is a 3.5 cm nodule');
    });

    test('is idempotent and handles empty input', () {
      final once = en('a comma b full stop new line c');
      expect(en(once), once);
      expect(en(''), '');
      expect(en('   '), '');
    });
  });

  group('Arabic', () {
    test('turns spoken Arabic commands into Arabic punctuation', () {
      expect(ar('لا توجد آفة بؤرية نقطة'), 'لا توجد آفة بؤرية.');
      expect(ar('الكبد فاصلة الطحال'), 'الكبد، الطحال');
      expect(ar('هل يوجد ورم علامة استفهام'), 'هل يوجد ورم؟');
      expect(ar('أ فاصلة منقوطة ب'), 'أ؛ ب');
      expect(ar('النتيجة نقطتان طبيعي'), 'النتيجة: طبيعي');
    });

    test('handles new line and new paragraph', () {
      expect(ar('السطر الأول سطر جديد السطر الثاني'), 'السطر الأول\nالسطر الثاني');
      expect(ar('أ فقرة جديدة ب'), 'أ\n\nب');
    });

    test('does not touch longer words (incl. with diacritics) containing a command', () {
      expect(ar('نقطةٌ'), 'نقطةٌ');
      expect(ar('normal'), 'normal');
    });

    test('does not apply English commands in Arabic, and vice versa', () {
      expect(ar('full stop'), 'full stop');
      expect(en('نقطة'), 'نقطة');
    });
  });
}
