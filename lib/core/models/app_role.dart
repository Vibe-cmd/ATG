/// Mirrors the `role_t` Postgres enum.
enum AppRole {
  client,
  mechanic,
  admin;

  /// The value stored in the database.
  String get db => name;

  String get label => switch (this) {
    AppRole.client => 'Client',
    AppRole.mechanic => 'Mechanic',
    AppRole.admin => 'Admin',
  };

  String get blurb => switch (this) {
    AppRole.client => 'Get help when your vehicle breaks down',
    AppRole.mechanic => 'Receive and accept nearby jobs',
    AppRole.admin => 'Verify mechanics and watch the platform',
  };

  static AppRole? tryParse(Object? raw) {
    for (final role in AppRole.values) {
      if (role.name == raw) return role;
    }
    return null;
  }
}
