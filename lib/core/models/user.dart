/// Real backend roles (Prisma `UserRole` enum). The mobile app only builds
/// full flows for [medicalCenterAdmin] (including an in-app "Technician mode")
/// and [radiologist] — there is no separate TECHNICIAN backend role.
/// [supportAgent] mirrors [systemAdmin]/[accountant]: recognized so login
/// doesn't crash, routed to the "use the web app" dead-end since there's no
/// mobile support-ticket flow.
enum UserRole {
  medicalCenterAdmin,
  radiologist,
  registrar,
  systemAdmin,
  accountant,
  supportAgent;

  static UserRole fromJson(String value) {
    switch (value) {
      case 'MEDICAL_CENTER_ADMIN':
        return UserRole.medicalCenterAdmin;
      case 'RADIOLOGIST':
        return UserRole.radiologist;
      case 'REGISTRAR':
        return UserRole.registrar;
      case 'SYSTEM_ADMIN':
        return UserRole.systemAdmin;
      case 'ACCOUNTANT':
        return UserRole.accountant;
      case 'SUPPORT_AGENT':
        return UserRole.supportAgent;
      default:
        throw ArgumentError('Unknown UserRole: $value');
    }
  }

  String toJson() {
    switch (this) {
      case UserRole.medicalCenterAdmin:
        return 'MEDICAL_CENTER_ADMIN';
      case UserRole.radiologist:
        return 'RADIOLOGIST';
      case UserRole.registrar:
        return 'REGISTRAR';
      case UserRole.systemAdmin:
        return 'SYSTEM_ADMIN';
      case UserRole.accountant:
        return 'ACCOUNTANT';
      case UserRole.supportAgent:
        return 'SUPPORT_AGENT';
    }
  }
}

class User {
  final String id;
  final String email;
  final String firstName;
  final String lastName;
  final UserRole role;
  final bool isActive;
  final bool onboardingComplete;
  final bool emailVerified;
  final String? adminRole;
  final List<String> permissions;
  final String? medicalCenterId;
  final String? radiologistId;
  final String? avatarUrl;

  const User({
    required this.id,
    required this.email,
    required this.firstName,
    required this.lastName,
    required this.role,
    required this.isActive,
    required this.onboardingComplete,
    required this.emailVerified,
    this.adminRole,
    this.permissions = const [],
    this.medicalCenterId,
    this.radiologistId,
    this.avatarUrl,
  });

  User copyWith({
    String? firstName,
    String? lastName,
    String? avatarUrl,
  }) {
    return User(
      id: id,
      email: email,
      firstName: firstName ?? this.firstName,
      lastName: lastName ?? this.lastName,
      role: role,
      isActive: isActive,
      onboardingComplete: onboardingComplete,
      emailVerified: emailVerified,
      adminRole: adminRole,
      permissions: permissions,
      medicalCenterId: medicalCenterId,
      radiologistId: radiologistId,
      avatarUrl: avatarUrl ?? this.avatarUrl,
    );
  }

  String get fullName => '$firstName $lastName'.trim();

  String get initials {
    final f = firstName.isNotEmpty ? firstName[0] : '';
    final l = lastName.isNotEmpty ? lastName[0] : '';
    final combined = '$f$l'.toUpperCase();
    return combined.isNotEmpty ? combined : email[0].toUpperCase();
  }

  factory User.fromJson(Map<String, dynamic> json) {
    return User(
      id: json['id'] as String,
      email: json['email'] as String,
      firstName: json['firstName'] as String? ?? '',
      lastName: json['lastName'] as String? ?? '',
      role: UserRole.fromJson(json['role'] as String),
      isActive: json['isActive'] as bool? ?? true,
      onboardingComplete: json['onboardingComplete'] as bool? ?? false,
      emailVerified: json['emailVerified'] as bool? ?? false,
      adminRole: json['adminRole'] as String?,
      permissions: (json['permissions'] as List?)?.cast<String>() ?? const [],
      medicalCenterId: (json['medicalCenter'] as Map<String, dynamic>?)?['id'] as String?,
      radiologistId: (json['radiologist'] as Map<String, dynamic>?)?['id'] as String?,
      avatarUrl: json['avatarUrl'] as String?,
    );
  }
}
