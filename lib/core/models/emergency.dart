/// Mirrors `emergency_kind_t` (the kinds a tile can log) and the `kind` text of
/// `emergency_numbers`.
enum EmergencyKind {
  general('general', 'Emergency'),
  ambulance('ambulance', 'Ambulance'),
  police('police', 'Police'),
  fire('fire', 'Fire brigade'),
  highwayHelpline('highway_helpline', 'Highway helpline'),

  /// Logged when crash detection starts an SOS (Phase 6). It has no tile and no
  /// row in the numbers list.
  crash('crash', 'Crash detected');

  const EmergencyKind(this.db, this.label);

  final String db;
  final String label;

  static EmergencyKind? tryParse(Object? raw) {
    for (final k in EmergencyKind.values) {
      if (k.db == raw) return k;
    }
    return null;
  }
}

/// One row of `emergency_numbers`.
class EmergencyNumber {
  const EmergencyNumber({
    required this.kind,
    required this.label,
    required this.number,
    this.region = 'India',
  });

  final EmergencyKind kind;
  final String label;
  final String number;
  final String region;

  static EmergencyNumber? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final kind = EmergencyKind.tryParse(raw['kind']);
    final label = raw['label'];
    final number = raw['number'];
    if (kind == null || label is! String || number is! String) return null;
    return EmergencyNumber(
      kind: kind,
      label: label,
      number: number,
      region: raw['region'] is String ? raw['region'] as String : 'India',
    );
  }
}

/// The numbers the Emergency screen shows when the database cannot be read
/// (no network, project paused). They match the seed rows of migration 0009,
/// so an emergency tile always works.
const defaultEmergencyNumbers = [
  EmergencyNumber(
    kind: EmergencyKind.general,
    label: 'Emergency (police, fire, ambulance)',
    number: '112',
  ),
  EmergencyNumber(
    kind: EmergencyKind.ambulance,
    label: 'Ambulance',
    number: '108',
    region: 'Maharashtra',
  ),
  EmergencyNumber(kind: EmergencyKind.police, label: 'Police', number: '100'),
  EmergencyNumber(
    kind: EmergencyKind.fire,
    label: 'Fire brigade',
    number: '101',
  ),
  EmergencyNumber(
    kind: EmergencyKind.highwayHelpline,
    label: 'Highway helpline (NHAI)',
    number: '1033',
  ),
];

/// Mirrors `source_t`: what started an emergency event.
enum EmergencySource {
  manual('manual'),
  crashDetect('crash_detect');

  const EmergencySource(this.db);

  final String db;
}
