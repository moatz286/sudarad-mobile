import 'package:dio/dio.dart';

import 'dio_client.dart';

/// One member of a center's "room" — either a contracted radiologist
/// (permanent, [isCoverage] false) or a temporarily-added covering
/// radiologist ([isCoverage] true). [memberId] is the contract or coverage
/// row's own id — what [CenterRoomApi.removeCoverage] takes (coverage
/// members only; a contract can't be ended from here, see CentersApi).
/// One weekday of the room's schedule: how many members are on shift in each
/// of its 24 (Khartoum) hours, plus the hours nobody / several members cover.
class DayCoverage {
  final int weekday;
  final List<int> hours;
  final int uncoveredHours;
  final int overlapHours;

  const DayCoverage({
    required this.weekday,
    required this.hours,
    required this.uncoveredHours,
    required this.overlapHours,
  });

  bool get hasShifts => hours.any((count) => count > 0);

  factory DayCoverage.fromJson(Map<String, dynamic> json) => DayCoverage(
    weekday: json['weekday'] as int? ?? 0,
    hours: ((json['hours'] as List?) ?? const [])
        .map((e) => (e as num).toInt())
        .toList(),
    uncoveredHours: json['uncoveredHours'] as int? ?? 0,
    overlapHours: json['overlapHours'] as int? ?? 0,
  );
}

/// One recurring shift pattern of a member for a scan type ('ALL' = any scan).
class RoomShift {
  final String modality;
  final List<int> weekdays;
  final int durationHours;
  final int startHour;

  const RoomShift({
    this.modality = 'ALL',
    this.weekdays = const [],
    this.durationHours = 8,
    this.startHour = 8,
  });
}

class RoomMember {
  final String memberId;
  final String radiologistId;
  final String firstName;
  final String lastName;
  final String email;
  final bool isCoverage;
  final List<int> weekdays;
  final int durationHours;
  final int startHour;
  final List<RoomShift> shifts;
  final List<String> reportableModalities;

  RoomMember({
    required this.memberId,
    required this.radiologistId,
    required this.firstName,
    required this.lastName,
    required this.email,
    required this.isCoverage,
    this.weekdays = const [],
    this.durationHours = 8,
    this.startHour = 8,
    this.shifts = const [],
    this.reportableModalities = const [],
  });

  /// The shift pattern for [modality], or an empty one.
  RoomShift shiftFor(String modality) => shifts.firstWhere(
    (shift) => shift.modality == modality,
    orElse: () => RoomShift(modality: modality),
  );

  String get fullName => '$firstName $lastName'.trim();

  factory RoomMember.fromJson(
    Map<String, dynamic> json, {
    required bool isCoverage,
    List<int> weekdays = const [],
    int durationHours = 8,
    int startHour = 8,
    List<RoomShift> shifts = const [],
  }) {
    final radiologist = json['radiologist'] as Map<String, dynamic>? ?? {};
    final user = radiologist['user'] as Map<String, dynamic>?;
    return RoomMember(
      memberId: json['id'] as String,
      radiologistId:
          json['radiologistId'] as String? ??
          radiologist['id'] as String? ??
          '',
      firstName: user?['firstName'] as String? ?? '',
      lastName: user?['lastName'] as String? ?? '',
      email: user?['email'] as String? ?? '',
      isCoverage: isCoverage,
      weekdays: weekdays,
      durationHours: durationHours,
      startHour: startHour,
      shifts: shifts,
      reportableModalities:
          (radiologist['reportableModalities'] as List?)?.cast<String>() ??
          const [],
    );
  }
}

/// A center's room: its contracted radiologists plus any active temporary
/// coverage. See docs/DATA_RETENTION_AND_PRIVACY.md (backend repo) — room
/// membership gates rebound-visibility for that center's studies once a
/// daily quota is set, not the initial upload.
class CenterRoom {
  final List<RoomMember> contracted;
  final List<RoomMember> covering;
  final String? roomLeadRadiologistId;
  final List<DayCoverage> coverage;
  final Map<String, List<DayCoverage>> coverageByModality;

  CenterRoom({
    required this.contracted,
    required this.covering,
    this.roomLeadRadiologistId,
    this.coverage = const [],
    this.coverageByModality = const {},
  });

  List<RoomMember> get all => [...contracted, ...covering];

  factory CenterRoom.fromJson(Map<String, dynamic> json) {
    final assignments = <String, List<RoomShift>>{};
    for (final item in (json['weekdayAssignments'] as List?) ?? const []) {
      final assignment = item as Map<String, dynamic>;
      assignments.putIfAbsent(assignment['radiologistId'] as String, () => []).add(
        RoomShift(
          modality: assignment['modality'] as String? ?? 'ALL',
          weekdays: ((assignment['weekdays'] as List?) ?? const []).cast<int>(),
          durationHours: assignment['durationHours'] as int? ?? 8,
          startHour: assignment['startHour'] as int? ?? 8,
        ),
      );
    }
    RoomShift anyScan(String id) => (assignments[id] ?? const []).firstWhere(
      (shift) => shift.modality == 'ALL',
      orElse: () => const RoomShift(),
    );
    return CenterRoom(
      roomLeadRadiologistId: json['roomLeadRadiologistId'] as String?,
      coverageByModality: {
        for (final entry
            in ((json['coverageByModality'] as Map?) ?? const {}).entries)
          entry.key as String: (entry.value as List)
              .map((e) => DayCoverage.fromJson(e as Map<String, dynamic>))
              .toList(),
      },
      coverage: ((json['coverage'] as List?) ?? const [])
          .map((e) => DayCoverage.fromJson(e as Map<String, dynamic>))
          .toList(),
      contracted: ((json['contracts'] as List?) ?? const []).map((e) {
        final member = e as Map<String, dynamic>;
        final radiologist =
            member['radiologist'] as Map<String, dynamic>? ?? const {};
        final id =
            member['radiologistId'] as String? ??
            radiologist['id'] as String? ??
            '';
        return RoomMember.fromJson(
          member,
          isCoverage: false,
          weekdays: anyScan(id).weekdays,
          durationHours: anyScan(id).durationHours,
          startHour: anyScan(id).startHour,
          shifts: assignments[id] ?? const [],
        );
      }).toList(),
      covering: ((json['coverages'] as List?) ?? const []).map((e) {
        final member = e as Map<String, dynamic>;
        final radiologist =
            member['radiologist'] as Map<String, dynamic>? ?? const {};
        final id =
            member['radiologistId'] as String? ??
            radiologist['id'] as String? ??
            '';
        return RoomMember.fromJson(
          member,
          isCoverage: true,
          weekdays: anyScan(id).weekdays,
          durationHours: anyScan(id).durationHours,
          startHour: anyScan(id).startHour,
          shifts: assignments[id] ?? const [],
        );
      }).toList(),
    );
  }
}

/// Client for the `/centers/:centerId/room/*` endpoints — a center's
/// contracted-radiologist "room": membership, the room lead (who can add/
/// remove temporary covering radiologists), and a shared daily claim quota.
class CenterRoomApi {
  final Dio _dio = DioClient.instance.dio;

  /// A center's room membership (contracted + covering radiologists).
  Future<CenterRoom> getRoom(String centerId) async {
    final response = await _dio.get('/centers/$centerId/room');
    return CenterRoom.fromJson(
      (response.data['data'] ?? response.data) as Map<String, dynamic>,
    );
  }

  Future<List<Map<String, dynamic>>> getMyLeadRooms() async {
    final response = await _dio.get('/center-room/my-room-leads');
    final list = (response.data['data'] ?? response.data) as List;
    return list.cast<Map<String, dynamic>>();
  }

  /// Room-lead only: adds a temporary covering radiologist. Fails if
  /// [radiologistId] is already a room member (contracted or covering).
  Future<void> addCoverage(String centerId, String radiologistId) async {
    await _dio.post(
      '/centers/$centerId/room/coverage',
      data: {'radiologistId': radiologistId},
    );
  }

  /// Room-lead only: ends a covering radiologist's temporary access.
  /// [coverageId] is the [RoomMember.memberId] of a covering (not
  /// contracted) member.
  Future<void> removeCoverage(String centerId, String coverageId) async {
    await _dio.delete('/centers/$centerId/room/coverage/$coverageId');
  }

  /// Center admin (own center) or system admin: sets the room's lead.
  /// [radiologistId] must already be an active room member.
  Future<void> setRoomLead(String centerId, String radiologistId) async {
    await _dio.patch(
      '/centers/$centerId/room/lead',
      data: {'radiologistId': radiologistId},
    );
  }

  /// Center admin (own center) or system admin: sets (or, with
  /// [quota] null, clears) the room's shared daily claim quota — applies
  /// uniformly to every room member. No quota preserves today's open-claim
  /// behavior.
  Future<void> setQuota(String centerId, int? quota) async {
    await _dio.patch('/centers/$centerId/room/quota', data: {'quota': quota});
  }

  /// Room-lead only: sets a member's recurring assigned weekdays.
  Future<void> setWeekdayAssignment(
    String centerId,
    String radiologistId,
    List<int> weekdays, {
    int durationHours = 8,
    int startHour = 8,
    String modality = 'ALL',
  }) async {
    await _dio.patch(
      '/centers/$centerId/room/schedule/$radiologistId',
      data: {
        'weekdays': weekdays,
        'durationHours': durationHours,
        'startHour': startHour,
        'modality': modality,
      },
    );
  }

  /// Radiologist only: searches available verified candidate radiologists for coverage.
  Future<List<Map<String, dynamic>>> searchCoverageCandidates(
    String centerId, {
    String? search,
  }) async {
    final response = await _dio.get(
      '/center-room/coverage-candidates',
      queryParameters: {
        'centerId': centerId,
        if (search != null && search.isNotEmpty) 'search': search,
      },
    );
    final list = (response.data['data'] ?? response.data) as List;
    return list.cast<Map<String, dynamic>>();
  }

  /// Radiologist only: lists pending room coverage invitations.
  Future<List<Map<String, dynamic>>> getMyCoverageInvitations() async {
    final response = await _dio.get('/center-room/my-coverage-invitations');
    final list = (response.data['data'] ?? response.data) as List;
    return list.cast<Map<String, dynamic>>();
  }

  /// Radiologist only: accepts a room coverage invitation.
  Future<void> acceptCoverageInvitation(String coverageId) async {
    await _dio.patch('/center-room/coverage/$coverageId/accept');
  }

  /// Radiologist only: rejects a room coverage invitation.
  Future<void> rejectCoverageInvitation(String coverageId) async {
    await _dio.patch('/center-room/coverage/$coverageId/reject');
  }
}
