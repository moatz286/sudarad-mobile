/// How a radiologist is engaged: paid per completed case, or under a fixed
/// contract with a center (see [ContractedRadiologist]).
enum WorkPreference {
  perCase,
  contracted;

  static WorkPreference fromJson(String value) {
    switch (value) {
      case 'PER_CASE':
        return WorkPreference.perCase;
      case 'CONTRACTED':
        return WorkPreference.contracted;
      default:
        throw ArgumentError('Unknown WorkPreference: $value');
    }
  }

  String toJson() {
    switch (this) {
      case WorkPreference.perCase:
        return 'PER_CASE';
      case WorkPreference.contracted:
        return 'CONTRACTED';
    }
  }
}

/// A radiologist's professional profile — license, specialization, work
/// preference, rating/tier, and capacity.
class RadiologistProfile {
  final String id;
  final String licenseNumber;
  final List<String> specialization;
  final WorkPreference workPreference;
  final double rating;
  final int totalReviews;
  final int slots;
  final String tier;
  final bool isVerified;
  final String? bio;
  final String? bravoWalletId;
  final bool bravoWalletVerified;
  final String? profileImage;
  final String? phone;
  final String? title;
  final bool teachingEnabled;
  final String? contractedCenterId;
  final String? contractedCenterName;
  final bool isRoomLead;

  /// Scan types this radiologist reports (CT, MRI, XRAY, FLUOROSCOPY); empty = all.
  final List<String> reportableModalities;

  const RadiologistProfile({
    required this.id,
    required this.licenseNumber,
    this.specialization = const [],
    required this.workPreference,
    this.rating = 0,
    this.totalReviews = 0,
    this.slots = 3,
    this.tier = 'STARTING',
    this.isVerified = false,
    this.bio,
    this.bravoWalletId,
    this.bravoWalletVerified = false,
    this.profileImage,
    this.phone,
    this.title,
    this.teachingEnabled = false,
    this.contractedCenterId,
    this.contractedCenterName,
    this.isRoomLead = false,
    this.reportableModalities = const [],
  });

  factory RadiologistProfile.fromJson(Map<String, dynamic> json) {
    // `contractedCenter` (a Contract row) -> its nested `center` (the
    // MedicalCenter) — present when this radiologist has an active
    // contract; used to conditionally show center-room management
    // (Profile's "My Room" section) when this radiologist is that
    // center's room lead.
    final contract = json['contractedCenter'] as Map<String, dynamic>?;
    final center = contract?['center'] as Map<String, dynamic>?;
    final radiologistId = json['id'] as String;
    return RadiologistProfile(
      id: radiologistId,
      licenseNumber: json['licenseNumber'] as String? ?? '',
      specialization:
          (json['specialization'] as List?)?.cast<String>() ?? const [],
      workPreference:
          WorkPreference.fromJson(json['workPreference'] as String? ?? 'PER_CASE'),
      rating: (json['rating'] as num?)?.toDouble() ?? 0,
      totalReviews: json['totalReviews'] as int? ?? 0,
      slots: json['slots'] as int? ?? 3,
      tier: json['tier'] as String? ?? 'STARTING',
      isVerified: json['isVerified'] as bool? ?? false,
      bio: json['bio'] as String?,
      bravoWalletId: json['bravoWalletId'] as String?,
      bravoWalletVerified: json['bravoWalletVerifiedAt'] != null,
      profileImage: json['profileImage'] as String?,
      phone: json['phone'] as String?,
      title: json['title'] as String?,
      teachingEnabled: json['teachingEnabled'] as bool? ?? false,
      contractedCenterId: center?['id'] as String?,
      contractedCenterName: center?['name'] as String?,
      isRoomLead: center != null && center['roomLeadRadiologistId'] == radiologistId,
      reportableModalities:
          (json['reportableModalities'] as List?)?.cast<String>() ?? const [],
    );
  }
}
