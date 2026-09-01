import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sudarad_mobile/app.dart';
import 'package:sudarad_mobile/core/providers/auth_provider.dart';
import 'package:sudarad_mobile/core/providers/locale_provider.dart';

/// Never touches secure storage/network/Hive — bootstrap() is a no-op so
/// the widget tree stays on the splash screen without any pending platform
/// channel calls or timers, keeping this a fast, deterministic smoke test.
/// (Hive/path_provider init is intentionally skipped here — this test never
/// reads/writes a box, and initializing them would require mocking the
/// path_provider platform channel. [localeProvider] is separately overridden
/// below for the same reason: SudaradApp.build watches it unconditionally,
/// and LocaleNotifier's default constructor also reads StorageService.)
class _NoopAuthNotifier extends AuthNotifier {
  _NoopAuthNotifier(super.ref);

  @override
  Future<void> bootstrap() async {}
}

void main() {
  testWidgets('SudaradApp boots to the splash screen', (WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authProvider.overrideWith((ref) => _NoopAuthNotifier(ref)),
          localeProvider.overrideWith((ref) => LocaleNotifier(const Locale('en'))),
        ],
        child: const SudaradApp(),
      ),
    );
    await tester.pump();

    expect(find.text('Sudarad'), findsOneWidget);
  });
}
