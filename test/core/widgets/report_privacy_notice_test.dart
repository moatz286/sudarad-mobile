import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sudarad_mobile/core/widgets/report_privacy_notice.dart';
import 'package:sudarad_mobile/l10n/generated/app_localizations.dart';

void main() {
  Widget host(Locale locale) => MaterialApp(
        locale: locale,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: const Scaffold(body: ReportPrivacyNotice()),
      );

  testWidgets('tells radiologists not to write patient data, in English', (tester) async {
    await tester.pumpWidget(host(const Locale('en')));
    expect(find.textContaining("Don't write patient data in the report"), findsOneWidget);
    expect(find.textContaining('reference number only'), findsOneWidget);
  });

  testWidgets('and in Arabic', (tester) async {
    await tester.pumpWidget(host(const Locale('ar')));
    expect(find.textContaining('لا تكتب بيانات المريض في التقرير'), findsOneWidget);
  });
}
