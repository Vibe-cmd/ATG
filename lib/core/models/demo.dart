/// A step the demo bot (a simulated mechanic) takes on a job. The names are
/// the `p_action` values of `demo_bot_act` (migration 0013).
enum BotAction {
  accept('accept'),
  enRoute('en_route'),
  arrived('arrived'),
  start('start'),
  quote('quote'),
  complete('complete');

  const BotAction(this.db);

  final String db;
}

/// What `demo_seed` reports.
class DemoSeedResult {
  const DemoSeedResult({required this.bots, required this.accounts});

  final int bots;
  final int accounts;

  factory DemoSeedResult.fromJson(Map<String, dynamic> json) => DemoSeedResult(
    bots: (json['bots'] as num?)?.toInt() ?? 0,
    accounts: (json['accounts'] as num?)?.toInt() ?? 0,
  );
}

/// What `demo_reset` removed.
class DemoResetResult {
  const DemoResetResult({
    this.requests = 0,
    this.emergencyEvents = 0,
    this.crashEvents = 0,
    this.sms = 0,
  });

  final int requests;
  final int emergencyEvents;
  final int crashEvents;
  final int sms;

  int get total => requests + emergencyEvents + crashEvents + sms;

  factory DemoResetResult.fromJson(Map<String, dynamic> json) =>
      DemoResetResult(
        requests: (json['requests'] as num?)?.toInt() ?? 0,
        emergencyEvents: (json['emergency_events'] as num?)?.toInt() ?? 0,
        crashEvents: (json['crash_events'] as num?)?.toInt() ?? 0,
        sms: (json['sms'] as num?)?.toInt() ?? 0,
      );
}

/// The fictional demo accounts (`supabase/seed/demo_accounts.sql`). The email
/// is `<handle>@<domain>`; the domain and the shared password come from the
/// build config, never from the code.
enum DemoAccount {
  client('demo_client', 'Demo Client', 'The driver: sends the SOS'),
  mechanic(
    'demo_mechanic',
    'Demo Mechanic',
    'A real mechanic login, for a second phone',
  ),
  admin('demo_admin', 'Demo Admin', 'Approves mechanics and sets fuel rates'),
  presenter(
    'demo_presenter',
    'Presenter',
    'Client and admin; becomes a mechanic in scene 5',
  );

  const DemoAccount(this.handle, this.label, this.hint);

  final String handle;
  final String label;
  final String hint;

  /// A fictional number in the invented +91 90000 range.
  String get phone => switch (this) {
    DemoAccount.client => '+919000000101',
    DemoAccount.mechanic => '+919000000102',
    DemoAccount.admin => '+919000000103',
    DemoAccount.presenter => '+919000000104',
  };

  String email(String domain) => '$handle@$domain';
}
