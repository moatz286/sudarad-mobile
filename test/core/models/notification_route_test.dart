import 'package:flutter_test/flutter_test.dart';
import 'package:sudarad_mobile/core/models/notification.dart';
import 'package:sudarad_mobile/core/router/app_router.dart';
import 'package:sudarad_mobile/core/router/deep_link_role.dart';
import 'package:sudarad_mobile/core/models/user.dart';
import 'package:sudarad_mobile/core/services/push_notification_service.dart';

void main() {
  group('notificationRoute', () {
    for (final type in ['CONSULTATION_REQUEST', 'CONSULTATION_RESPONSE', 'CONSULTATION_MESSAGE']) {
      test('$type opens the consultation chat', () {
        expect(
          notificationRoute(type: type, data: {'consultationId': 'c-1', 'studyId': 's-1'}),
          '/radiologist/collaboration/c-1',
        );
      });
    }

    test('has no destination without a consultationId', () {
      expect(notificationRoute(type: 'CONSULTATION_REQUEST', data: {}), isNull);
      expect(notificationRoute(type: 'CONSULTATION_REQUEST', data: null), isNull);
      expect(notificationRoute(type: 'CONSULTATION_REQUEST', data: {'consultationId': ''}), isNull);
    });

    test('ignores other notification types and does not trust a server-sent path', () {
      expect(notificationRoute(type: 'STUDY_CLAIMED', data: {'consultationId': 'c-1'}), isNull);
      expect(notificationRoute(type: null, data: {'consultationId': 'c-1'}), isNull);
      expect(
        notificationRoute(
            type: 'CONSULTATION_MESSAGE', data: {'consultationId': 'c-1', 'path': 'https://evil.example'}),
        '/radiologist/collaboration/c-1',
      );
    });

    test('url-encodes the id', () {
      expect(notificationRoute(type: 'CONSULTATION_MESSAGE', data: {'consultationId': 'a/b'}),
          '/radiologist/collaboration/a%2Fb');
    });
  });

  group('AppNotification', () {
    AppNotification make(String type, Map<String, dynamic>? data) => AppNotification.fromJson({
          'id': 'n1',
          'userId': 'u1',
          'type': type,
          'title': 't',
          'message': 'm',
          'isRead': false,
          'createdAt': '2026-11-17T10:00:00.000Z',
          'data': data,
        });

    test('exposes routePath and consultationId for consultation notifications', () {
      final n = make('CONSULTATION_REQUEST', {'consultationId': 'c-1'});
      expect(n.routePath, '/radiologist/collaboration/c-1');
      expect(n.consultationId, 'c-1');
    });

    test('has neither for other notifications', () {
      final n = make('PAYMENT', {'consultationId': 'c-1'});
      expect(n.routePath, isNull);
      expect(n.consultationId, isNull);
    });
  });

  group('push payloads (FCM data is all strings)', () {
    test('routeForMessage builds the chat route from type + consultationId', () {
      expect(
        PushNotificationService.routeForMessage({
          'type': 'CONSULTATION_MESSAGE',
          'consultationId': 'c-9',
          'studyId': 's-1',
          'path': '/radiologist/consultations/c-9',
        }),
        '/radiologist/collaboration/c-9',
      );
    });

    test('routeForMessage is null for pushes with no destination', () {
      expect(PushNotificationService.routeForMessage({'studyId': 's-1'}), isNull);
    });
  });

  group('web consultation path (what the backend puts in data.path)', () {
    test('remaps to the mobile chat route', () {
      expect(remapWebPath('/radiologist/consultations/c-1'), '/radiologist/collaboration/c-1');
    });

    test('does not remap the bare list path', () {
      expect(remapWebPath('/radiologist/consultations/'), isNull);
    });

    test('the chat and viewer routes are radiologist-only deep links', () {
      for (final path in ['/radiologist/collaboration/c-1', '/radiologist/consultation-viewer/s-1']) {
        expect(isDeepLinkAllowedForRole(path, UserRole.radiologist, false), isTrue, reason: path);
        expect(isDeepLinkAllowedForRole(path, UserRole.medicalCenterAdmin, false), isFalse, reason: path);
      }
    });
  });
}
