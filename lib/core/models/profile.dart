import 'app_role.dart';

/// One row of `profiles`. Immutable; use [copyWith] for local edits.
class Profile {
  const Profile({
    required this.id,
    required this.fullName,
    required this.roles,
    required this.activeRole,
    this.phone,
    this.phoneVerified = false,
    this.email,
    this.photoUrl,
    this.emergencyContactName,
    this.emergencyContactPhone,
    this.language = 'en',
  });

  final String id;
  final String fullName;
  final String? phone;
  final bool phoneVerified;
  final String? email;
  final String? photoUrl;
  final List<AppRole> roles;
  final AppRole activeRole;
  final String? emergencyContactName;
  final String? emergencyContactPhone;
  final String language;

  bool get isAdmin => roles.contains(AppRole.admin);
  bool get isMechanic => roles.contains(AppRole.mechanic);

  /// First name for greetings, falling back to a friendly word.
  String get firstName {
    final parts = fullName.trim().split(RegExp(r'\s+'));
    return parts.first.isEmpty ? 'there' : parts.first;
  }

  factory Profile.fromJson(Map<String, dynamic> json) {
    final roles = ((json['roles'] as List?) ?? const [])
        .map(AppRole.tryParse)
        .whereType<AppRole>()
        .toList();
    if (roles.isEmpty) roles.add(AppRole.client);
    final active = AppRole.tryParse(json['active_role']) ?? roles.first;
    return Profile(
      id: json['id'] as String,
      fullName: (json['full_name'] as String?) ?? '',
      phone: json['phone'] as String?,
      phoneVerified: (json['phone_verified'] as bool?) ?? false,
      email: json['email'] as String?,
      photoUrl: json['photo_url'] as String?,
      roles: roles,
      activeRole: roles.contains(active) ? active : roles.first,
      emergencyContactName: json['emergency_contact_name'] as String?,
      emergencyContactPhone: json['emergency_contact_phone'] as String?,
      language: (json['language'] as String?) ?? 'en',
    );
  }

  Profile copyWith({
    String? fullName,
    String? phone,
    bool? phoneVerified,
    AppRole? activeRole,
    List<AppRole>? roles,
    String? emergencyContactName,
    String? emergencyContactPhone,
  }) {
    return Profile(
      id: id,
      fullName: fullName ?? this.fullName,
      phone: phone ?? this.phone,
      phoneVerified: phoneVerified ?? this.phoneVerified,
      email: email,
      photoUrl: photoUrl,
      roles: roles ?? this.roles,
      activeRole: activeRole ?? this.activeRole,
      emergencyContactName: emergencyContactName ?? this.emergencyContactName,
      emergencyContactPhone:
          emergencyContactPhone ?? this.emergencyContactPhone,
      language: language,
    );
  }
}
