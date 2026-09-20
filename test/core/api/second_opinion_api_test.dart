import 'package:flutter_test/flutter_test.dart';
import 'package:sudarad_mobile/core/api/second_opinion_api.dart';

import '../../support/fake_http_client_adapter.dart';

void main() {
  late FakeHttpClientAdapter adapter;
  late SecondOpinionApi api;

  setUp(() {
    adapter = installFakeAdapter();
    api = SecondOpinionApi();
  });

  group('request', () {
    test('POSTs to /second-opinion/request with only the given fields', () async {
      adapter.queueJson({
        'id': 'so-1',
        'studyId': 'study-1',
        'status': 'PENDING',
        'priority': 'NORMAL',
        'requestingCenter': {'name': 'Test Center'},
        'requestedBy': {'name': 'Admin'},
      });

      await api.request(studyId: 'study-1', reason: 'Second look', priority: 'NORMAL');

      expect(adapter.requests, hasLength(1));
      final req = adapter.requests.single;
      expect(req.method, 'POST');
      expect(req.path, '/second-opinion/request');
      final body = req.data as Map;
      expect(body['studyId'], 'study-1');
      expect(body['reason'], 'Second look');
      expect(body['priority'], 'NORMAL');
      // Omitted/empty optional fields must not be sent at all.
      expect(body.containsKey('originalReportId'), isFalse);
      expect(body.containsKey('specificQuestions'), isFalse);
      expect(body.containsKey('offeredPrice'), isFalse);
      expect(body.containsKey('specificRadiologistId'), isFalse);
    });

    test('includes optional fields only when provided', () async {
      adapter.queueJson({
        'id': 'so-2',
        'studyId': 'study-1',
        'status': 'PENDING',
        'priority': 'URGENT',
        'requestingCenter': {'name': 'Test Center'},
        'requestedBy': {'name': 'Admin'},
      });

      await api.request(
        studyId: 'study-1',
        originalReportId: 'report-1',
        specificQuestions: 'Malignant?',
        priority: 'URGENT',
        offeredPrice: 150,
      );

      final body = adapter.requests.single.data as Map;
      expect(body['originalReportId'], 'report-1');
      expect(body['specificQuestions'], 'Malignant?');
      expect(body['offeredPrice'], 150);
    });
  });

  test('center() GETs /second-opinion/center with an optional status filter', () async {
    adapter.queueJson([]);
    await api.center(status: 'PENDING');

    final req = adapter.requests.single;
    expect(req.method, 'GET');
    expect(req.path, '/second-opinion/center');
    expect(req.queryParameters['status'], 'PENDING');
  });

  test('cancel() PATCHes /second-opinion/:id/cancel', () async {
    adapter.queueJson({
      'id': 'so-1',
      'studyId': 'study-1',
      'status': 'EXPIRED',
      'priority': 'NORMAL',
      'requestingCenter': {'name': 'Test Center'},
      'requestedBy': {'name': 'Admin'},
    });

    final result = await api.cancel('so-1');

    final req = adapter.requests.single;
    expect(req.method, 'PATCH');
    expect(req.path, '/second-opinion/so-1/cancel');
    expect(result.status, 'EXPIRED');
  });

  test('feedback() POSTs rating and comment under the backend\'s "feedback" key, not "comment"', () async {
    // Regression test: the backend's SecondOpinionFeedbackDto field is
    // literally named `feedback`, not `comment` - sending the wrong key
    // means the comment silently never saves. Caught once already during
    // manual implementation; this guards it from recurring.
    adapter.queueJson({
      'id': 'so-1',
      'studyId': 'study-1',
      'status': 'COMPLETED',
      'priority': 'NORMAL',
      'requestingCenter': {'name': 'Test Center'},
      'requestedBy': {'name': 'Admin'},
    });

    await api.feedback('so-1', rating: 5, comment: 'Great work');

    final req = adapter.requests.single;
    expect(req.method, 'POST');
    expect(req.path, '/second-opinion/so-1/feedback');
    final body = req.data as Map;
    expect(body['rating'], 5);
    expect(body['feedback'], 'Great work');
    expect(body.containsKey('comment'), isFalse);
  });

  test('feedback() omits the feedback key when no comment is given', () async {
    adapter.queueJson({
      'id': 'so-1',
      'studyId': 'study-1',
      'status': 'COMPLETED',
      'priority': 'NORMAL',
      'requestingCenter': {'name': 'Test Center'},
      'requestedBy': {'name': 'Admin'},
    });

    await api.feedback('so-1', rating: 4);

    final body = adapter.requests.single.data as Map;
    expect(body.containsKey('feedback'), isFalse);
  });

  group('SecondOpinion.fromJson / needsPayment / isExpired', () {
    test('needsPayment is true only when priced and unpaid', () {
      final unpaid = SecondOpinion.fromJson(_baseJson(price: 150, paymentId: null));
      final paid = SecondOpinion.fromJson(_baseJson(price: 150, paymentId: 'pay-1'));
      final free = SecondOpinion.fromJson(_baseJson(price: null, paymentId: null));

      expect(unpaid.needsPayment, isTrue);
      expect(paid.needsPayment, isFalse);
      expect(free.needsPayment, isFalse);
    });

    test('isExpired is true only for a PENDING request past its deadline', () {
      final expiredPending = SecondOpinion.fromJson(_baseJson(
        status: 'PENDING',
        expiresAt: DateTime.now().subtract(const Duration(days: 1)).toIso8601String(),
      ));
      final futurePending = SecondOpinion.fromJson(_baseJson(
        status: 'PENDING',
        expiresAt: DateTime.now().add(const Duration(days: 1)).toIso8601String(),
      ));
      final pastButAccepted = SecondOpinion.fromJson(_baseJson(
        status: 'ACCEPTED',
        expiresAt: DateTime.now().subtract(const Duration(days: 1)).toIso8601String(),
      ));

      expect(expiredPending.isExpired, isTrue);
      expect(futurePending.isExpired, isFalse);
      expect(pastButAccepted.isExpired, isFalse);
    });

    test('parses a nested study object for studyId/studyInstanceUID/modality', () {
      final so = SecondOpinion.fromJson({
        'id': 'so-1',
        'status': 'PENDING',
        'priority': 'NORMAL',
        'requestingCenter': {'name': 'Test Center'},
        'requestedBy': {'name': 'Admin'},
        'study': {
          'id': 'study-1',
          'studyInstanceUID': '1.2.3',
          'modality': 'CT',
        },
      });

      expect(so.studyId, 'study-1');
      expect(so.studyInstanceUID, '1.2.3');
      expect(so.modality, 'CT');
    });
  });
}

Map<String, dynamic> _baseJson({
  String status = 'PENDING',
  double? price,
  String? paymentId,
  String? expiresAt,
}) {
  return {
    'id': 'so-1',
    'studyId': 'study-1',
    'status': status,
    'priority': 'NORMAL',
    'requestingCenter': {'name': 'Test Center'},
    'requestedBy': {'name': 'Admin'},
    if (price != null) 'price': price,
    'paymentId': paymentId,
    if (expiresAt != null) 'expiresAt': expiresAt,
  };
}
