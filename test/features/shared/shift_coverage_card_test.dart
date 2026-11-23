import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:sudarad_mobile/core/api/center_room_api.dart';
import 'package:sudarad_mobile/features/shared/center_room/shift_coverage_card.dart';
import 'package:sudarad_mobile/l10n/generated/app_localizations.dart';

DayCoverage day(int weekday, List<int> hours) => DayCoverage(
  weekday: weekday,
  hours: hours,
  uncoveredHours: hours.where((c) => c == 0).length,
  overlapHours: hours.where((c) => c > 1).length,
);

Future<void> pump(WidgetTester tester, List<DayCoverage> coverage) async {
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('en'),
      home: Scaffold(body: SingleChildScrollView(child: ShiftCoverageCard(coverageByModality: {'ALL': coverage}))),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async => initializeDateFormatting());

  final none = List.filled(24, 0);

  testWidgets('warns about hours nobody covers on a day with shifts', (tester) async {
    await pump(tester, [
      day(0, [...List.filled(8, 0), ...List.filled(8, 1), ...List.filled(8, 0)]),
      for (var d = 1; d < 7; d++) day(d, none),
    ]);

    expect(find.byKey(const ValueKey('coverage-note-0')), findsOneWidget);
    expect(find.textContaining('16 hours have nobody on shift'), findsOneWidget);
    expect(find.byKey(const ValueKey('coverage-note-1')), findsNothing);
  });

  testWidgets('flags overlapping specialists', (tester) async {
    await pump(tester, [
      day(0, List.filled(24, 2)),
      for (var d = 1; d < 7; d++) day(d, none),
    ]);

    expect(find.textContaining('more than one specialist'), findsOneWidget);
  });

  testWidgets('confirms a day covered exactly once', (tester) async {
    await pump(tester, [
      day(0, List.filled(24, 1)),
      for (var d = 1; d < 7; d++) day(d, none),
    ]);

    expect(find.textContaining('all 24 hours covered'), findsOneWidget);
  });

  testWidgets('renders nothing when the backend sent no coverage', (tester) async {
    await pump(tester, const []);

    expect(find.byType(Container), findsNothing);
  });

  testWidgets('draws a separate chart and warnings for each scan type', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: Scaffold(
          body: SingleChildScrollView(
            child: ShiftCoverageCard(
              coverageByModality: {
                'CT': [day(0, List.filled(24, 1)), for (var d = 1; d < 7; d++) day(d, none)],
                'MRI': [
                  day(0, [...List.filled(12, 1), ...List.filled(12, 0)]),
                  for (var d = 1; d < 7; d++) day(d, none),
                ],
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('CT coverage'), findsOneWidget);
    expect(find.text('MRI coverage'), findsOneWidget);
    expect(find.byKey(const ValueKey('coverage-note-MRI-0')), findsOneWidget);
    expect(find.textContaining('12 hours have nobody on shift'), findsOneWidget);
  });
}
