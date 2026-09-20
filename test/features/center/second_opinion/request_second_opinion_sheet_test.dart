import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sudarad_mobile/core/api/second_opinion_api.dart';
import 'package:sudarad_mobile/features/center/second_opinion/request_second_opinion_sheet.dart';
import 'package:sudarad_mobile/l10n/generated/app_localizations.dart';

import '../../../support/fake_http_client_adapter.dart';

/// Pumps a minimal app with a button that opens the sheet via
/// [RequestSecondOpinionSheet.show] (the real static entry point every
/// caller uses), capturing whatever it resolves to.
Future<SecondOpinion?> _openSheet(
  WidgetTester tester, {
  String studyId = 'study-1',
  String? originalReportId,
}) async {
  SecondOpinion? result;
  await tester.pumpWidget(MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Builder(
      builder: (context) => Scaffold(
        body: ElevatedButton(
          onPressed: () async {
            result = await RequestSecondOpinionSheet.show(
              context,
              studyId: studyId,
              originalReportId: originalReportId,
            );
          },
          child: const Text('open'),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return result;
}

void main() {
  late FakeHttpClientAdapter adapter;

  setUp(() {
    adapter = installFakeAdapter();
  });

  testWidgets('submits with default fields and resolves with the created request', (tester) async {
    adapter.queueJson({
      'id': 'so-1',
      'studyId': 'study-1',
      'originalReportId': 'report-1',
      'status': 'PENDING',
      'priority': 'NORMAL',
      'requestingCenter': {'name': 'Test Center'},
      'requestedBy': {'name': 'Admin'},
    });

    await _openSheet(tester, originalReportId: 'report-1');
    expect(find.text('Request Second Opinion'), findsOneWidget);

    await tester.tap(find.text('Send Request'));
    await tester.pumpAndSettle();

    expect(adapter.requests, hasLength(1));
    final body = adapter.requests.single.data as Map;
    expect(body['studyId'], 'study-1');
    expect(body['originalReportId'], 'report-1');
    expect(body['priority'], 'NORMAL');

    // The sheet should have closed itself after a successful submit.
    expect(find.text('Request Second Opinion'), findsNothing);
  });

  testWidgets('selecting Urgent sends priority: URGENT', (tester) async {
    adapter.queueJson({
      'id': 'so-1',
      'studyId': 'study-1',
      'status': 'PENDING',
      'priority': 'URGENT',
      'requestingCenter': {'name': 'Test Center'},
      'requestedBy': {'name': 'Admin'},
    });

    await _openSheet(tester);
    await tester.tap(find.text('Urgent'));
    await tester.pump();
    await tester.tap(find.text('Send Request'));
    await tester.pumpAndSettle();

    final body = adapter.requests.single.data as Map;
    expect(body['priority'], 'URGENT');
  });

  testWidgets('shows an error and stays open when the request fails', (tester) async {
    adapter.queueError({'message': 'A second opinion request already exists for this study'});

    await _openSheet(tester);
    await tester.tap(find.text('Send Request'));
    await tester.pumpAndSettle();

    expect(find.text('Failed to request a second opinion. Please try again.'), findsOneWidget);
    // Still open, so the caller never gets a bogus success result.
    expect(find.text('Request Second Opinion'), findsOneWidget);
  });
}
