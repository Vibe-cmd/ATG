/// Mirrors the `crash_preset_t` Postgres enum.
///
/// The numbers are tunable heuristics for a prototype, not safety-certified
/// values (DESIGN.md section 6). "Low" means low sensitivity: only a severe
/// impact is taken seriously, so there are fewer false alarms.
enum CrashPreset {
  low,
  medium,
  high,
  custom,
  demo;

  static CrashPreset parse(Object? raw) => CrashPreset.values.firstWhere(
    (p) => p.name == raw,
    orElse: () => CrashPreset.medium,
  );

  String get db => name;

  String get label => switch (this) {
    CrashPreset.low => 'Low',
    CrashPreset.medium => 'Medium',
    CrashPreset.high => 'High',
    CrashPreset.custom => 'Custom',
    CrashPreset.demo => 'Demo',
  };

  /// One line under the chip.
  String get hint => switch (this) {
    CrashPreset.low => 'Severe impacts only. Fewest false alarms.',
    CrashPreset.medium => 'A hard impact. The everyday choice.',
    CrashPreset.high => 'Moderate impacts too. More false alarms.',
    CrashPreset.custom => 'Your own numbers.',
    CrashPreset.demo => 'A firm shake triggers it. For the presentation.',
  };
}

/// Mirrors the `crash_outcome_t` Postgres enum: what a detected crash became.
enum CrashOutcome {
  cancelled,
  sosSent,
  test;

  /// The database value (`sos_sent`).
  String get db => switch (this) {
    CrashOutcome.cancelled => 'cancelled',
    CrashOutcome.sosSent => 'sos_sent',
    CrashOutcome.test => 'test',
  };
}

/// The accepted range of each number, shared by the settings screen and the
/// tests. The database enforces the same ranges (migration 0012).
abstract final class CrashLimits {
  static const thresholdMin = 1.5;
  static const thresholdMax = 10.0;
  static const stillnessMin = 1;
  static const stillnessMax = 15;
  static const countdownMin = 5;
  static const countdownMax = 60;
  static const minSpeedMin = 0;
  static const minSpeedMax = 120;
}

/// One user's crash detection settings (a row of `crash_settings`).
class CrashSettings {
  const CrashSettings({
    required this.enabled,
    required this.preset,
    required this.thresholdG,
    required this.stillnessSeconds,
    required this.countdownSeconds,
    required this.requireDriving,
    required this.minSpeedKmh,
    required this.alertContact,
    required this.autoOpenSos,
  });

  /// What a user has before they save anything: off, the medium preset.
  static const defaults = CrashSettings(
    enabled: false,
    preset: CrashPreset.medium,
    thresholdG: 4.0,
    stillnessSeconds: 6,
    countdownSeconds: 20,
    requireDriving: true,
    minSpeedKmh: 15,
    alertContact: true,
    autoOpenSos: true,
  );

  final bool enabled;
  final CrashPreset preset;

  /// Acceleration, in g, at or above which a hit counts as an impact.
  final double thresholdG;

  /// How long the phone must lie still after the impact.
  final int stillnessSeconds;

  /// How long the driver has to cancel before the SOS goes out.
  final int countdownSeconds;

  /// Only react when the phone is moving like a car.
  final bool requireDriving;
  final int minSpeedKmh;

  /// Send the trusted contact an SMS with the location link.
  final bool alertContact;

  /// Start an SOS request automatically when the countdown ends.
  final bool autoOpenSos;

  /// The numbers of a preset, keeping the switches (`enabled`, contact, SOS).
  /// `custom` keeps the current numbers.
  CrashSettings withPreset(CrashPreset next) {
    final base = switch (next) {
      CrashPreset.low => (
        g: 6.0,
        still: 8,
        count: 30,
        driving: true,
        speed: 20,
      ),
      CrashPreset.medium => (
        g: 4.0,
        still: 6,
        count: 20,
        driving: true,
        speed: 15,
      ),
      CrashPreset.high => (
        g: 3.0,
        still: 4,
        count: 15,
        driving: true,
        speed: 10,
      ),
      CrashPreset.demo => (
        g: 2.0,
        still: 2,
        count: 10,
        driving: false,
        speed: 0,
      ),
      CrashPreset.custom => null,
    };
    if (base == null) return copyWith(preset: next);
    return copyWith(
      preset: next,
      thresholdG: base.g,
      stillnessSeconds: base.still,
      countdownSeconds: base.count,
      requireDriving: base.driving,
      minSpeedKmh: base.speed,
    );
  }

  /// True when the numbers differ from the named preset (the screen then
  /// shows "Custom").
  bool matchesPreset(CrashPreset p) {
    if (p == CrashPreset.custom) return true;
    final t = withPreset(p);
    return t.thresholdG == thresholdG &&
        t.stillnessSeconds == stillnessSeconds &&
        t.countdownSeconds == countdownSeconds &&
        t.requireDriving == requireDriving &&
        t.minSpeedKmh == minSpeedKmh;
  }

  /// The problems with the numbers, in plain language; empty when valid.
  List<String> get problems => [
    if (thresholdG < CrashLimits.thresholdMin ||
        thresholdG > CrashLimits.thresholdMax)
      'The impact threshold is ${CrashLimits.thresholdMin} to '
          '${CrashLimits.thresholdMax.round()} g.',
    if (stillnessSeconds < CrashLimits.stillnessMin ||
        stillnessSeconds > CrashLimits.stillnessMax)
      'The stillness time is ${CrashLimits.stillnessMin} to '
          '${CrashLimits.stillnessMax} seconds.',
    if (countdownSeconds < CrashLimits.countdownMin ||
        countdownSeconds > CrashLimits.countdownMax)
      'The countdown is ${CrashLimits.countdownMin} to '
          '${CrashLimits.countdownMax} seconds.',
    if (minSpeedKmh < CrashLimits.minSpeedMin ||
        minSpeedKmh > CrashLimits.minSpeedMax)
      'The minimum speed is ${CrashLimits.minSpeedMin} to '
          '${CrashLimits.minSpeedMax} km/h.',
  ];

  factory CrashSettings.fromJson(Map<String, dynamic> json) => CrashSettings(
    enabled: (json['enabled'] as bool?) ?? false,
    preset: CrashPreset.parse(json['preset']),
    thresholdG: ((json['threshold_g'] as num?) ?? 4.0).toDouble(),
    stillnessSeconds: ((json['stillness_seconds'] as num?) ?? 6).toInt(),
    countdownSeconds: ((json['countdown_seconds'] as num?) ?? 20).toInt(),
    requireDriving: (json['require_driving'] as bool?) ?? true,
    minSpeedKmh: ((json['min_speed_kmh'] as num?) ?? 15).toInt(),
    alertContact: (json['alert_contact'] as bool?) ?? true,
    autoOpenSos: (json['auto_open_sos'] as bool?) ?? true,
  );

  Map<String, dynamic> toRpcParams() => {
    'p_enabled': enabled,
    'p_preset': preset.db,
    'p_threshold_g': thresholdG,
    'p_stillness_seconds': stillnessSeconds,
    'p_countdown_seconds': countdownSeconds,
    'p_require_driving': requireDriving,
    'p_min_speed_kmh': minSpeedKmh,
    'p_alert_contact': alertContact,
    'p_auto_open_sos': autoOpenSos,
  };

  CrashSettings copyWith({
    bool? enabled,
    CrashPreset? preset,
    double? thresholdG,
    int? stillnessSeconds,
    int? countdownSeconds,
    bool? requireDriving,
    int? minSpeedKmh,
    bool? alertContact,
    bool? autoOpenSos,
  }) => CrashSettings(
    enabled: enabled ?? this.enabled,
    preset: preset ?? this.preset,
    thresholdG: thresholdG ?? this.thresholdG,
    stillnessSeconds: stillnessSeconds ?? this.stillnessSeconds,
    countdownSeconds: countdownSeconds ?? this.countdownSeconds,
    requireDriving: requireDriving ?? this.requireDriving,
    minSpeedKmh: minSpeedKmh ?? this.minSpeedKmh,
    alertContact: alertContact ?? this.alertContact,
    autoOpenSos: autoOpenSos ?? this.autoOpenSos,
  );

  @override
  bool operator ==(Object other) =>
      other is CrashSettings &&
      other.enabled == enabled &&
      other.preset == preset &&
      other.thresholdG == thresholdG &&
      other.stillnessSeconds == stillnessSeconds &&
      other.countdownSeconds == countdownSeconds &&
      other.requireDriving == requireDriving &&
      other.minSpeedKmh == minSpeedKmh &&
      other.alertContact == alertContact &&
      other.autoOpenSos == autoOpenSos;

  @override
  int get hashCode => Object.hash(
    enabled,
    preset,
    thresholdG,
    stillnessSeconds,
    countdownSeconds,
    requireDriving,
    minSpeedKmh,
    alertContact,
    autoOpenSos,
  );
}
