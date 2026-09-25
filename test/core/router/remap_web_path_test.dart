import 'package:flutter_test/flutter_test.dart';
import 'package:sudarad_mobile/core/router/app_router.dart';

void main() {
  group('remapWebPath', () {
    test('strips the /center/ prefix from support paths', () {
      expect(remapWebPath('/center/support/tickets'), '/support/tickets');
      expect(remapWebPath('/center/support/tickets/abc123'), '/support/tickets/abc123');
      expect(remapWebPath('/center/support/new'), '/support/new');
      expect(remapWebPath('/center/support/help'), '/support/help');
    });

    test('maps a radiologist study detail link to the read-only viewer', () {
      expect(remapWebPath('/radiologist/studies/abc123'), '/radiologist/viewer/abc123');
    });

    test('leaves paths that already match a mobile route unchanged (returns null)', () {
      expect(remapWebPath('/center/studies/abc123'), isNull);
      expect(remapWebPath('/center/dashboard'), isNull);
      expect(remapWebPath('/radiologist/reports/abc123'), isNull);
      expect(remapWebPath('/registrar/cases/abc123'), isNull);
    });

    test('returns null for web-only paths with no mobile equivalent (falls through to home)', () {
      expect(remapWebPath('/center/billing'), isNull);
      expect(remapWebPath('/admin/dashboard'), isNull);
      expect(remapWebPath('/public/viewer'), isNull);
    });
  });
}
