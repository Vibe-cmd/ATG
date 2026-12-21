import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import 'geo.dart';

/// "Arriving", "3 min" or "—" for the ETA pill. Rounds up, so the pill never
/// promises "0 min" while the mechanic is still on the road.
String etaLabel(double? minutes) {
  if (minutes == null) return '—';
  if (minutes < 0.5) return 'Arriving';
  return '${minutes.ceil()} min';
}

/// "1.2 km" or "350 m".
String distanceLabel(double? km) {
  if (km == null) return '';
  if (km < 1) return '${(km * 100).round() * 10} m';
  return '${km.toStringAsFixed(1)} km';
}

/// A position fix older than this means the mechanic's phone went quiet.
const staleAfter = Duration(seconds: 12);

bool isStale(DateTime? at, DateTime now) =>
    at == null || now.difference(at) > staleAfter;

/// Whether the live map should say "Signal lost". Only while the mechanic is
/// on the way. After a position has arrived it means that position went
/// quiet; before any has arrived it means [staleAfter] has passed since the
/// screen first saw the mechanic set off (so a healthy trip never shows it in
/// its first seconds).
bool signalLost({
  required bool onTheWay,
  required DateTime now,
  DateTime? fixAt,
  DateTime? waitingSince,
}) {
  if (!onTheWay) return false;
  if (fixAt != null) return isStale(fixAt, now);
  return now.difference(waitingSince ?? now) > staleAfter;
}

/// Where the simulated trip starts. A demo mechanic often sits in the same
/// place as the client (both phones are at Baner Road), so there would be
/// nothing to watch. If the two are closer than [minKm], the trip starts
/// [startKm] away to the south-west instead. Used only in the Demo profile.
LatLng demoTripStart(
  LatLng mechanic,
  LatLng client, {
  double minKm = 0.5,
  double startKm = 1.5,
}) {
  if (haversineKm(mechanic, client) >= minKm) return mechanic;
  const kmPerDegLat = 111.19;
  final kmPerDegLng = kmPerDegLat * math.cos(client.latitude * math.pi / 180);
  final d = startKm / math.sqrt2;
  return LatLng(
    client.latitude - d / kmPerDegLat,
    client.longitude - d / kmPerDegLng,
  );
}

/// Clock text for a job timeline ("6:42 pm"), or an empty string.
String clockText(DateTime? at) {
  if (at == null) return '';
  final h = at.hour % 12 == 0 ? 12 : at.hour % 12;
  final m = at.minute.toString().padLeft(2, '0');
  return '$h:$m ${at.hour < 12 ? 'am' : 'pm'}';
}
