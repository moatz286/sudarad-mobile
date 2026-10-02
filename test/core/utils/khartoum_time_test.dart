import 'package:flutter_test/flutter_test.dart';
import 'package:sudarad_mobile/core/utils/khartoum_time.dart';

void main() {
  // 22:30 UTC on 1 Oct is 00:30 on 2 Oct in Khartoum (UTC+2, no DST).
  final afterKhartoumMidnight = DateTime.utc(2026, 10, 1, 22, 30);

  test('toKhartoum shifts an instant to Khartoum wall-clock time', () {
    final k = toKhartoum(afterKhartoumMidnight);
    expect([k.year, k.month, k.day, k.hour, k.minute], [2026, 10, 2, 0, 30]);
  });

  test('toKhartoum gives the same result for a UTC and a local DateTime', () {
    expect(toKhartoum(afterKhartoumMidnight.toLocal()),
        toKhartoum(afterKhartoumMidnight));
  });

  test('KhartoumDateFormat renders in Khartoum time', () {
    expect(KhartoumDateFormat('yyyy-MM-dd HH:mm').format(afterKhartoumMidnight),
        '2026-10-02 00:30');
    expect(KhartoumDateFormat.Hm('en_US').format(afterKhartoumMidnight), '00:30');
    expect(KhartoumDateFormat.yMMMd('en_US').format(afterKhartoumMidnight),
        'Oct 2, 2026');
  });

  test('named constructors keep intl behaviour and chaining', () {
    final f = KhartoumDateFormat.yMMMd('en_US').add_Hm();
    expect(f, isA<KhartoumDateFormat>());
    expect(f.format(afterKhartoumMidnight), 'Oct 2, 2026 00:30');
  });
}
