import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sudarad_mobile/core/widgets/room_entry_tile.dart';
import 'package:sudarad_mobile/l10n/generated/app_localizations.dart';

void main() {
  testWidgets('shows the room name and opens it when tapped', (tester) async {
    var opened = 0;
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: RoomEntryTile(centerName: 'Twilight', onTap: () => opened++),
      ),
    ));

    expect(find.text('Twilight Room'), findsOneWidget);
    expect(find.textContaining('radiologists, schedule'), findsOneWidget);

    await tester.tap(find.byType(RoomEntryTile));
    expect(opened, 1);
  });
}
