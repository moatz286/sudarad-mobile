import 'package:flutter_test/flutter_test.dart';
import 'package:sudarad_mobile/core/api/center_room_api.dart';
import 'package:sudarad_mobile/core/api/radiologist_api.dart';
import 'package:sudarad_mobile/core/api/studies_api.dart';
import 'package:sudarad_mobile/core/api/teaching_library_api.dart';

void main() {
  group('ViewerToken.fromJson', () {
    test('parses the scoped token and token-free iframe URL', () {
      final expiry = DateTime.utc(2026, 11, 1, 12);
      final token = ViewerToken.fromJson({
        'viewerToken': 'scoped-viewer-token',
        'viewerUrl': 'https://viewer.example/viewer?configUrl=token-bearing',
        'iframeViewerUrl': 'https://viewer.example/viewer?apiBaseUrl=staging',
        'configUrl': 'https://api.example/config?token=scoped-viewer-token',
        'tokenExpiry': expiry.millisecondsSinceEpoch,
      });

      expect(token.viewerToken, 'scoped-viewer-token');
      expect(token.iframeViewerUrl, contains('apiBaseUrl=staging'));
      expect(token.iframeViewerUrl, isNot(contains('token=')));
      expect(token.tokenExpiry.millisecondsSinceEpoch, expiry.millisecondsSinceEpoch);
    });
  });

  group('contract and room invitation models', () {
    test('parses center details from a contract invitation', () {
      final invitation = ContractInvitation.fromJson({
        'id': 'contract-1',
        'startDate': '2026-11-01T00:00:00.000Z',
        'endDate': '2027-11-01T00:00:00.000Z',
        'center': {
          'id': 'center-1',
          'name': 'Sudarad Imaging',
          'city': 'Khartoum',
          'address': 'Main Street',
        },
      });

      expect(invitation.centerId, 'center-1');
      expect(invitation.centerName, 'Sudarad Imaging');
      expect(invitation.centerCity, 'Khartoum');
    });

    test('attaches backend weekday assignments to room members', () {
      final room = CenterRoom.fromJson({
        'contracts': [
          {
            'id': 'contract-1',
            'radiologistId': 'rad-1',
            'radiologist': {
              'id': 'rad-1',
              'user': {
                'firstName': 'Amina',
                'lastName': 'Hassan',
                'email': 'amina@example.com',
              },
            },
          },
        ],
        'coverages': [],
        'roomLeadRadiologistId': 'rad-1',
        'weekdayAssignments': [
          {
            'radiologistId': 'rad-1',
            'weekdays': [0, 3, 5],
            'durationHours': 12,
            'startHour': 20,
          },
        ],
        'coverage': [
          {
            'weekday': 0,
            'hours': List.filled(24, 1),
            'uncoveredHours': 0,
            'overlapHours': 0,
          },
        ],
      });

      expect(room.contracted.single.weekdays, [0, 3, 5]);
      expect(room.contracted.single.durationHours, 12);
      expect(room.contracted.single.startHour, 20);
      expect(room.coverage.single.hasShifts, isTrue);
      expect(room.covering, isEmpty);
      expect(room.roomLeadRadiologistId, 'rad-1');
    });
  });

  test('parses a teaching favorite release state', () {
    final favorite = TeachingFavorite.fromJson({
      'id': 'favorite-1',
      'studyId': 'study-1',
      'releasedToLibrary': true,
      'releasedAt': '2026-11-01T10:00:00.000Z',
      'study': {'id': 'study-1', 'completedAt': '2026-10-30T10:00:00.000Z'},
    });

    expect(favorite.releasedToLibrary, isTrue);
    expect(favorite.releasedAt, isNotNull);
  });
}
