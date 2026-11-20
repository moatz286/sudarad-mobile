import 'package:flutter_test/flutter_test.dart';
import 'package:sudarad_mobile/core/models/study.dart';

void main() {
  Map<String, dynamic> base() => {
        'id': 's1',
        'studyInstanceUID': '1.2',
        'modality': 'CT',
        'status': 'PENDING',
        'createdAt': '2026-11-22T08:00:00.000Z',
      };

  test('parses the shift stage and deadline', () {
    final s = Study.fromJson({
      ...base(),
      'shiftStage': 'OWNER',
      'shiftDeadlineAt': '2026-11-22T20:00:00.000Z',
    });
    expect(s.shiftStage, 'OWNER');
    expect(s.shiftDeadlineAt, DateTime.utc(2026, 11, 22, 20));
  });

  test('an ordinary study has no shift info', () {
    final s = Study.fromJson(base());
    expect(s.shiftStage, isNull);
    expect(s.shiftDeadlineAt, isNull);
  });

  test('copyWith keeps the shift info', () {
    final s = Study.fromJson({...base(), 'shiftStage': 'ROOM', 'shiftDeadlineAt': '2026-11-22T20:00:00.000Z'});
    expect(s.copyWith(description: 'x').shiftStage, 'ROOM');
  });
}
