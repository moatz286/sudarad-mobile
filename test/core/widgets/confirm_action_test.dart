import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sudarad_mobile/core/widgets/confirm_action.dart';
import 'package:sudarad_mobile/l10n/generated/app_localizations.dart';

void main() {
  Future<void> open(WidgetTester tester, void Function(bool) onResult) async {
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async => onResult(await confirmAction(
              context,
              title: 'Approve report',
              message: 'Approve this report?',
              confirmLabel: 'Approve',
            )),
            child: const Text('go'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
  }

  testWidgets('does nothing until the user decides, and returns true on confirm', (tester) async {
    bool? result;
    await open(tester, (v) => result = v);

    expect(find.text('Approve this report?'), findsOneWidget);
    expect(result, isNull);

    await tester.tap(find.text('Approve'));
    await tester.pumpAndSettle();
    expect(result, isTrue);
  });

  testWidgets('returns false on Cancel', (tester) async {
    bool? result;
    await open(tester, (v) => result = v);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(result, isFalse);
  });
}
