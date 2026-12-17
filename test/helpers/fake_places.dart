import 'package:atg/core/models/emergency.dart';
import 'package:atg/core/models/place.dart';
import 'package:atg/core/services/emergency_repository.dart';
import 'package:atg/core/utils/result.dart';
import 'package:latlong2/latlong.dart';

/// Places around Baner Road (the simulated position), fictional names, so
/// widget tests never depend on the bundled OpenStreetMap file.
List<Place> samplePlaces() => const [
  Place(
    id: 'test/pump-near',
    kind: PlaceKind.fuel,
    name: 'Test Pump Near',
    brand: 'Demo Oil',
    point: LatLng(18.5600, 73.7875),
    fuels: {FuelOption.petrol, FuelOption.diesel},
  ),
  Place(
    id: 'test/pump-far',
    kind: PlaceKind.fuel,
    name: 'Test Pump Far',
    point: LatLng(18.5800, 73.8000),
    fuels: {FuelOption.petrol},
  ),
  Place(
    id: 'test/cng',
    kind: PlaceKind.fuel,
    name: 'Test CNG Station',
    point: LatLng(18.5650, 73.7900),
    fuels: {FuelOption.cng},
  ),
  Place(
    id: 'test/charger',
    kind: PlaceKind.charging,
    name: 'Test Charger',
    point: LatLng(18.5620, 73.7890),
  ),
  Place(
    id: 'test/hospital-near',
    kind: PlaceKind.hospital,
    name: 'Test Hospital Near',
    point: LatLng(18.5610, 73.7880),
  ),
  Place(
    id: 'test/hospital-far',
    kind: PlaceKind.hospital,
    name: 'Test Hospital Far',
    point: LatLng(18.5900, 73.8100),
  ),
];

class LoggedEvent {
  const LoggedEvent(
    this.kind,
    this.position, [
    this.source = EmergencySource.manual,
  ]);

  final EmergencyKind kind;
  final EmergencySource source;
  final LatLng? position;
}

/// The emergency numbers and event log in memory.
class FakeEmergencyRepository implements EmergencyRepository {
  FakeEmergencyRepository({List<EmergencyNumber>? numbers})
    : rows = [...(numbers ?? defaultEmergencyNumbers)];

  final List<EmergencyNumber> rows;
  final events = <LoggedEvent>[];

  /// Make `numbers()` fail (offline).
  Failure? numbersFailure;

  /// Make `logEvent` fail.
  Failure? logFailure;

  @override
  Future<Result<List<EmergencyNumber>>> numbers() async {
    final f = numbersFailure;
    return f == null ? Ok(List.of(rows)) : Err(f);
  }

  @override
  Future<Result<void>> logEvent(
    EmergencyKind kind, {
    LatLng? position,
    EmergencySource source = EmergencySource.manual,
  }) async {
    final f = logFailure;
    if (f != null) return Err(f);
    events.add(LoggedEvent(kind, position, source));
    return const Ok(null);
  }

  @override
  Future<Result<void>> setNumber(
    EmergencyKind kind, {
    required String label,
    required String number,
  }) async {
    final i = rows.indexWhere((r) => r.kind == kind);
    if (i < 0) {
      return const Err(
        Failure(FailureKind.notFound, 'We could not find that.'),
      );
    }
    rows[i] = EmergencyNumber(
      kind: kind,
      label: label,
      number: number,
      region: rows[i].region,
    );
    return const Ok(null);
  }
}
