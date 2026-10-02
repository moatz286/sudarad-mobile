import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sudarad_mobile/features/technician/direct_receive/link_study_request_sheet.dart';
import 'package:sudarad_mobile/l10n/generated/app_localizations.dart';

import '../../support/fake_http_client_adapter.dart';

Future<void> _open(WidgetTester tester, void Function(String?) onResult) async {
  await tester.pumpWidget(MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Builder(
      builder: (context) => Scaffold(
        body: ElevatedButton(
          onPressed: () async => onResult(await showLinkStudyRequestSheet(context)),
          child: const Text('open'),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

void main() {
  late FakeHttpClientAdapter adapter;

  setUp(() {
    adapter = installFakeAdapter();
    adapter.queueJson([
      {
        'id': 'req-1',
        'centerId': 'center-1',
        'createdById': 'user-1',
        'patientName': 'Test Patient',
        'modality': 'CT',
        'status': 'PENDING',
        'clinicalData': 'x',
        'clinicalQuestion': 'y',
        'createdAt': '2026-10-02T08:00:00.000Z',
      },
    ]);
  });

  testWidgets('offers no way to upload without linking, and says linking is required', (tester) async {
    await _open(tester, (_) {});

    expect(find.text('Upload without linking'), findsNothing);
    expect(find.text('A study can only be uploaded once it is linked to a pending study request.'), findsOneWidget);
    expect(find.text('Cancel'), findsOneWidget);
  });

  testWidgets('cancelling resolves to null, so callers must not upload', (tester) async {
    String? result = 'unset';
    await _open(tester, (r) => result = r);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(result, isNull);
  });

  testWidgets('picking a request resolves to its id', (tester) async {
    String? result;
    await _open(tester, (r) => result = r);

    await tester.tap(find.text('Test Patient'));
    await tester.pumpAndSettle();

    expect(result, 'req-1');
  });
}
