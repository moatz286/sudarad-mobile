import 'package:flutter_test/flutter_test.dart';
import 'package:sudarad_mobile/core/models/user.dart';
import 'package:sudarad_mobile/core/router/deep_link_role.dart';

void main() {
  test('does not restore a radiologist route for a center account', () {
    expect(
      isDeepLinkAllowedForRole(
        '/radiologist/dashboard',
        UserRole.medicalCenterAdmin,
        false,
      ),
      isFalse,
    );
  });

  test('preserves a compatible deep link and query', () {
    expect(
      isDeepLinkAllowedForRole(
        '/radiologist/viewer/study-1?tab=images',
        UserRole.radiologist,
        false,
      ),
      isTrue,
    );
  });
}