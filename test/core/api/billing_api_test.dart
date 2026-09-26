import 'package:flutter_test/flutter_test.dart';
import 'package:sudarad_mobile/core/api/billing_api.dart';

void main() {
  group('LedgerPage.fromJson', () {
    // The real shape from the backend: `data` and `meta` are siblings on
    // the response envelope itself (see the TransformInterceptor, which
    // unwraps a service's `{ data, meta }` return value onto the envelope
    // rather than double-nesting it) — not nested one level deeper the
    // way every other single-object billing endpoint's response is.
    // Regression test for a bug where the API method passed
    // `response.data['data']` (the raw array) to this parser instead of
    // the whole envelope, crashing the `as Map<String, dynamic>` cast.
    test('reads data/meta as siblings on the envelope', () {
      final json = {
        'statusCode': 200,
        'message': 'Success',
        'data': [
          {
            'id': 'entry-1',
            'type': 'TOPUP',
            'amount': 500.0,
            'balanceAfter': 500.0,
            'note': null,
            'createdAt': '2026-09-01T10:00:00.000Z',
          },
        ],
        'meta': {'total': 1, 'page': 1, 'limit': 20, 'totalPages': 1},
        'timestamp': '2026-09-26T00:00:00.000Z',
        'path': '/api/v1/billing/center/me/ledger',
      };

      final page = LedgerPage.fromJson(json);

      expect(page.data, hasLength(1));
      expect(page.data.first.type, 'TOPUP');
      expect(page.data.first.amount, 500.0);
      expect(page.total, 1);
      expect(page.page, 1);
      expect(page.totalPages, 1);
    });

    test('handles an empty ledger', () {
      final json = {
        'data': <dynamic>[],
        'meta': {'total': 0, 'page': 1, 'limit': 20, 'totalPages': 0},
      };

      final page = LedgerPage.fromJson(json);

      expect(page.data, isEmpty);
      expect(page.total, 0);
    });
  });
}
