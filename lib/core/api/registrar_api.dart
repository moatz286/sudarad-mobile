import 'package:dio/dio.dart';
import 'dio_client.dart';

/// A registrar's own profile (a trainee/resident working under a
/// supervising specialist radiologist).
class RegistrarProfile {
  final String id;
  final String? phone;
  final String? institution;
  final int? graduationYear;
  final List<String> specialization;

  RegistrarProfile({
    required this.id,
    this.phone,
    this.institution,
    this.graduationYear,
    this.specialization = const [],
  });

  factory RegistrarProfile.fromJson(Map<String, dynamic> json) => RegistrarProfile(
        id: json['id'] as String,
        phone: json['phone'] as String?,
        institution: json['institution'] as String?,
        graduationYear: json['graduationYear'] as int?,
        specialization: (json['specialization'] as List?)?.cast<String>() ?? const [],
      );
}

/// Summary of the study behind a [RegistrarCase].
class RegistrarCaseStudy {
  final String id;
  final String patientName;
  final String? modality;
  final String status;
  final String? centerName;
  final DateTime? createdAt;

  RegistrarCaseStudy({
    required this.id,
    required this.patientName,
    this.modality,
    required this.status,
    this.centerName,
    this.createdAt,
  });

  factory RegistrarCaseStudy.fromJson(Map<String, dynamic> json) {
    final center = json['center'] as Map<String, dynamic>?;
    return RegistrarCaseStudy(
      id: json['id'] as String? ?? '',
      patientName: json['patientName'] as String? ?? 'Unknown patient',
      modality: json['modality'] as String?,
      status: json['status'] as String? ?? 'PENDING',
      centerName: center?['name'] as String?,
      createdAt: json['createdAt'] != null ? DateTime.tryParse(json['createdAt'] as String) : null,
    );
  }
}

/// A case assigned to the current registrar for drafting a report.
class RegistrarCase {
  final String id;
  final String studyId;
  final RegistrarCaseStudy study;

  RegistrarCase({required this.id, required this.studyId, required this.study});

  factory RegistrarCase.fromJson(Map<String, dynamic> json) {
    final study = json['study'] as Map<String, dynamic>? ?? const {};
    return RegistrarCase(
      id: json['id'] as String? ?? '',
      studyId: (json['studyId'] as String?) ?? study['id'] as String? ?? '',
      study: RegistrarCaseStudy.fromJson(study),
    );
  }
}

/// A registrar found via search, or embedded in a roster link — the search
/// endpoint returns the full Registrar row, but only these fields are used.
class RegistrarSearchResult {
  final String userId;
  final String name;
  final String email;
  final String? institution;

  RegistrarSearchResult({
    required this.userId,
    required this.name,
    required this.email,
    this.institution,
  });

  factory RegistrarSearchResult.fromJson(Map<String, dynamic> json) {
    final user = json['user'] as Map<String, dynamic>?;
    final firstName = user?['firstName'] as String?;
    final lastName = user?['lastName'] as String?;
    final name = [firstName, lastName].where((e) => e != null && e.isNotEmpty).join(' ');
    return RegistrarSearchResult(
      userId: user?['id'] as String? ?? '',
      name: name.isEmpty ? 'Registrar' : name,
      email: user?['email'] as String? ?? '',
      institution: json['institution'] as String?,
    );
  }
}

/// A registrar on a specialist's roster (`SpecialistRegistrar` join row).
/// Note: use [registrarUserId] (not the row's own [id]) for remove/assign
/// calls — a real quirk confirmed against the backend response shape.
class SpecialistRegistrarLink {
  final String id;
  final String registrarUserId;
  final String registrarName;
  final String? institution;
  final double? revenueSharePercent;
  final bool isActive;

  SpecialistRegistrarLink({
    required this.id,
    required this.registrarUserId,
    required this.registrarName,
    this.institution,
    this.revenueSharePercent,
    required this.isActive,
  });

  factory SpecialistRegistrarLink.fromJson(Map<String, dynamic> json) {
    final registrar = json['registrar'] as Map<String, dynamic>?;
    final user = registrar?['user'] as Map<String, dynamic>?;
    final firstName = user?['firstName'] as String?;
    final lastName = user?['lastName'] as String?;
    final name = [firstName, lastName].where((e) => e != null && e.isNotEmpty).join(' ');
    return SpecialistRegistrarLink(
      id: json['id'] as String? ?? '',
      registrarUserId: user?['id'] as String? ?? '',
      registrarName: name.isEmpty ? 'Registrar' : name,
      institution: registrar?['institution'] as String?,
      revenueSharePercent: (json['revenueSharePercent'] as num?)?.toDouble(),
      isActive: json['isActive'] as bool? ?? true,
    );
  }
}

/// A case assigned to one of a specialist's registrars. Backend's list
/// endpoint doesn't select patientName/center — expect those to be absent.
class SpecialistCase {
  final String id;
  final String studyId;
  final bool isCompleted;
  final String? modality;
  final String? description;
  final String? status;
  final String? registrarName;

  SpecialistCase({
    required this.id,
    required this.studyId,
    required this.isCompleted,
    this.modality,
    this.description,
    this.status,
    this.registrarName,
  });

  factory SpecialistCase.fromJson(Map<String, dynamic> json) {
    final study = json['study'] as Map<String, dynamic>?;
    final registrar = json['registrar'] as Map<String, dynamic>?;
    final user = registrar?['user'] as Map<String, dynamic>?;
    final firstName = user?['firstName'] as String?;
    final lastName = user?['lastName'] as String?;
    final name = [firstName, lastName].where((e) => e != null && e.isNotEmpty).join(' ');
    return SpecialistCase(
      id: json['id'] as String? ?? '',
      studyId: json['studyId'] as String? ?? '',
      isCompleted: json['isCompleted'] as bool? ?? false,
      modality: study?['modality'] as String?,
      description: study?['description'] as String?,
      status: study?['status'] as String?,
      registrarName: name.isEmpty ? null : name,
    );
  }
}

/// A registrar-submitted report awaiting specialist approval.
class PendingApproval {
  final String reportId;
  final String studyId;
  final String content;
  final String? impression;
  final String? studyModality;
  final String? studyDescription;
  final String submitterName;

  PendingApproval({
    required this.reportId,
    required this.studyId,
    required this.content,
    this.impression,
    this.studyModality,
    this.studyDescription,
    required this.submitterName,
  });

  factory PendingApproval.fromJson(Map<String, dynamic> json) {
    final study = json['study'] as Map<String, dynamic>?;
    final registrar = json['registrar'] as Map<String, dynamic>?;
    final user = registrar?['user'] as Map<String, dynamic>?;
    final firstName = user?['firstName'] as String?;
    final lastName = user?['lastName'] as String?;
    final name = [firstName, lastName].where((e) => e != null && e.isNotEmpty).join(' ');
    return PendingApproval(
      reportId: json['id'] as String? ?? '',
      studyId: json['studyId'] as String? ?? '',
      content: json['content'] as String? ?? '',
      impression: json['impression'] as String?,
      studyModality: study?['modality'] as String?,
      studyDescription: study?['description'] as String?,
      submitterName: name.isEmpty ? 'Registrar' : name,
    );
  }
}

/// Client for the `/registrars/*` endpoints. Covers two distinct roles
/// against the same resource: a registrar managing their own profile/cases,
/// and a supervising specialist managing their "Teaching Panel" roster of
/// registrars, case assignments, and report approvals.
class RegistrarApi {
  final Dio _dio = DioClient.instance.dio;

  /// The current user's own registrar profile.
  Future<RegistrarProfile> getMyProfile() async {
    final response = await _dio.get('/registrars/me');
    final data = response.data['data'] ?? response.data;
    return RegistrarProfile.fromJson(data as Map<String, dynamic>);
  }

  /// Partially updates the current registrar's profile fields.
  Future<RegistrarProfile> updateMyProfile({
    String? phone,
    String? institution,
    int? graduationYear,
    List<String>? specialization,
  }) async {
    final response = await _dio.patch('/registrars/me', data: {
      if (phone != null) 'phone': phone,
      if (institution != null) 'institution': institution,
      if (graduationYear != null) 'graduationYear': graduationYear,
      if (specialization != null) 'specialization': specialization,
    });
    final data = response.data['data'] ?? response.data;
    return RegistrarProfile.fromJson(data as Map<String, dynamic>);
  }

  /// Cases currently assigned to the current registrar.
  Future<List<RegistrarCase>> getMyCases() async {
    final response = await _dio.get('/registrars/me/cases');
    final data = (response.data['data'] ?? response.data) as List;
    return data.map((e) => RegistrarCase.fromJson(e as Map<String, dynamic>)).toList();
  }

  // ---- Specialist ("Teaching Panel") side ----

  /// Searches all registrars by name/email/institution, to find one to add
  /// to the specialist's roster.
  Future<List<RegistrarSearchResult>> searchRegistrars(String query) async {
    final response = await _dio.get('/registrars/search', queryParameters: {'q': query});
    final data = (response.data['data'] ?? response.data) as List;
    return data.map((e) => RegistrarSearchResult.fromJson(e as Map<String, dynamic>)).toList();
  }

  /// The registrars on the current specialist's teaching roster.
  Future<List<SpecialistRegistrarLink>> getMyRegistrars() async {
    final response = await _dio.get('/registrars/teaching/my-registrars');
    final data = (response.data['data'] ?? response.data) as List;
    return data.map((e) => SpecialistRegistrarLink.fromJson(e as Map<String, dynamic>)).toList();
  }

  /// Adds a registrar to the specialist's roster, optionally setting the
  /// revenue share they earn on cases they complete.
  Future<void> addRegistrar({required String registrarUserId, double? revenueSharePercent}) async {
    await _dio.post('/registrars/teaching/add', data: {
      'registrarUserId': registrarUserId,
      if (revenueSharePercent != null) 'revenueSharePercent': revenueSharePercent,
    });
  }

  /// Changes a rostered registrar's revenue share percentage.
  Future<void> updateRevenue({required String registrarUserId, double? revenueSharePercent}) async {
    await _dio.patch('/registrars/teaching/revenue', data: {
      'registrarUserId': registrarUserId,
      'revenueSharePercent': revenueSharePercent,
    });
  }

  /// Removes a registrar from the specialist's roster. Note: takes the
  /// registrar's *user* id, matching [SpecialistRegistrarLink.registrarUserId]
  /// rather than the join row's own id.
  Future<void> removeRegistrar(String registrarUserId) async {
    await _dio.delete('/registrars/teaching/$registrarUserId');
  }

  /// Assigns a study to one of the specialist's rostered registrars for
  /// them to draft a report on.
  Future<void> assignCase({required String studyId, required String registrarUserId}) async {
    await _dio.post('/registrars/teaching/assign-case', data: {
      'studyId': studyId,
      'registrarUserId': registrarUserId,
    });
  }

  /// Unassigns a case, freeing it up to be assigned to someone else.
  Future<void> unassignCase(String caseId) async {
    await _dio.delete('/registrars/teaching/case/$caseId');
  }

  /// All cases currently assigned across the specialist's roster.
  Future<List<SpecialistCase>> getSpecialistCases() async {
    final response = await _dio.get('/registrars/teaching/cases');
    final data = (response.data['data'] ?? response.data) as List;
    return data.map((e) => SpecialistCase.fromJson(e as Map<String, dynamic>)).toList();
  }

  /// Registrar-submitted reports awaiting the specialist's sign-off.
  Future<List<PendingApproval>> getPendingApprovals() async {
    final response = await _dio.get('/registrars/teaching/pending-approvals');
    final data = (response.data['data'] ?? response.data) as List;
    return data.map((e) => PendingApproval.fromJson(e as Map<String, dynamic>)).toList();
  }

  /// Approves or rejects a registrar's draft report, with an optional note
  /// (e.g. explaining requested changes on rejection).
  Future<void> approveReport(String reportId, {required bool approve, String? note}) async {
    await _dio.post('/registrars/teaching/approve/$reportId', data: {
      'approve': approve,
      if (note != null && note.isNotEmpty) 'note': note,
    });
  }
}
