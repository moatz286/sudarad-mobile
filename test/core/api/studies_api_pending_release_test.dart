import 'package:flutter_test/flutter_test.dart';
import 'package:sudarad_mobile/core/api/studies_api.dart';

void main() {
  group('PendingReleasePage.fromJson', () {
    // The backend's getPendingRelease service returns
    // `{ data, total, page, limit }` as flat siblings (not nested under
    // `meta` the way BillingApi's ledger is) — and the TransformInterceptor
    // only ever forwards a service return value's `data`/`meta` keys, so
    // `total`/`page`/`limit` never actually reach the HTTP response at
    // all; only `data` does. This is why the page tracks `hasMore` via a
    // full-page heuristic instead of a real total. Regression test for a
    // bug where the API method passed `response.data['data']` (the raw
    // array) to this parser instead of the whole envelope, crashing the
    // `as Map<String, dynamic>` cast.
    test('parses the study list from the envelope (no total/page/limit present)', () {
      final json = {
        'statusCode': 200,
        'message': 'Success',
        'data': [
          {
            'studyId': 'study-1',
            'studyInstanceUID': '1.2.3.4',
            'maskedPhone': '09****1234',
            'consentCaptured': true,
            'recommendClinicalDelivery': false,
            'finalizedAt': '2026-09-20T10:00:00.000Z',
          },
        ],
        'timestamp': '2026-09-26T00:00:00.000Z',
        'path': '/api/v1/studies/pending-release',
      };

      final page = PendingReleasePage.fromJson(json, page: 1, requestedLimit: 20);

      expect(page.data, hasLength(1));
      expect(page.data.first.studyId, 'study-1');
      expect(page.data.first.consentCaptured, isTrue);
      // Only 1 of a requested 20 came back — not a full page, so no more.
      expect(page.hasMore, isFalse);
    });

    test('hasMore is true when a full page comes back', () {
      final json = {
        'data': List.generate(
            20,
            (i) => {
                  'studyId': 'study-$i',
                  'studyInstanceUID': '1.2.3.$i',
                  'consentCaptured': false,
                  'recommendClinicalDelivery': false,
                }),
      };

      final page = PendingReleasePage.fromJson(json, page: 1, requestedLimit: 20);

      expect(page.data, hasLength(20));
      expect(page.hasMore, isTrue);
    });

    test('handles an empty pending-release list', () {
      final page = PendingReleasePage.fromJson({'data': <dynamic>[]}, page: 1, requestedLimit: 20);

      expect(page.data, isEmpty);
      expect(page.hasMore, isFalse);
    });
  });
}
