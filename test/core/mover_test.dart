import 'package:atg/core/services/mover_service.dart';
import 'package:atg/core/utils/geo.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

void main() {
  const a = LatLng(18.5590, 73.7868); // Baner Road
  const b = LatLng(18.5612, 73.8045); // Aundh, about 1.9 km east
  const mid = LatLng(18.5600, 73.7950);

  group('RouteWalker', () {
    test('measures the route in kilometres', () {
      final w = RouteWalker([a, b]);
      expect(w.totalKm, closeTo(haversineKm(a, b), 1e-9));
      final two = RouteWalker([a, mid, b]);
      expect(
        two.totalKm,
        closeTo(haversineKm(a, mid) + haversineKm(mid, b), 1e-9),
      );
    });

    test('pointAt gives the start, the end and a point in between', () {
      final w = RouteWalker([a, b]);
      expect(w.pointAt(0), a);
      expect(w.pointAt(-3), a);
      expect(w.pointAt(w.totalKm), b);
      expect(w.pointAt(w.totalKm + 5), b);
      final half = w.pointAt(w.totalKm / 2);
      expect(half.latitude, closeTo((a.latitude + b.latitude) / 2, 1e-6));
      expect(half.longitude, closeTo((a.longitude + b.longitude) / 2, 1e-6));
    });

    test('pointAt follows the bend of a multi-segment route', () {
      final w = RouteWalker([a, mid, b]);
      expect(
        w.pointAt(haversineKm(a, mid)).latitude,
        closeTo(mid.latitude, 1e-6),
      );
      // Walking past the bend: the distance from the start keeps growing.
      final far = w.pointAt(haversineKm(a, mid) + 0.5);
      expect(haversineKm(mid, far), closeTo(0.5, 0.01));
    });

    test('a single point or an empty route does not crash', () {
      expect(RouteWalker([a]).totalKm, 0);
      expect(RouteWalker([a]).pointAt(1), a);
      expect(RouteWalker(const []).totalKm, 0);
    });
  });

  group('etaMinutes', () {
    test('is distance over speed in minutes, and falls with time warp', () {
      expect(etaMinutes(3, 30), closeTo(6, 1e-9));
      expect(etaMinutes(3, 30, timeWarp: 5), closeTo(1.2, 1e-9));
      expect(etaMinutes(3, 30, timeWarp: 10), closeTo(0.6, 1e-9));
    });

    test('is zero when there is nothing left or no speed', () {
      expect(etaMinutes(0, 30), 0);
      expect(etaMinutes(-1, 30), 0);
      expect(etaMinutes(3, 0), 0);
    });
  });

  group('SimMover', () {
    // 36 000 km/h and a 5 ms tick move 0.05 km per tick, so the 1.9 km route
    // takes about 38 ticks and the test runs in a fraction of a second.
    const mover = SimMover(tick: Duration(milliseconds: 5));

    test(
      'walks the whole route, then reports done at the destination',
      () async {
        final fixes = await mover.follow([a, b], speedKmh: 36000).toList();
        expect(fixes.first.traveledKm, 0);
        expect(fixes.first.point, a);
        expect(fixes.first.done, isFalse);
        expect(fixes.last.done, isTrue);
        expect(fixes.last.point, b);
        expect(fixes.last.remainingKm, 0);
        expect(fixes.where((f) => f.done), hasLength(1));
      },
    );

    test('distance only ever grows and remaining only ever falls', () async {
      final fixes = await mover.follow([a, mid, b], speedKmh: 36000).toList();
      for (var i = 1; i < fixes.length; i++) {
        expect(
          fixes[i].traveledKm,
          greaterThanOrEqualTo(fixes[i - 1].traveledKm),
        );
        expect(
          fixes[i].remainingKm,
          lessThanOrEqualTo(fixes[i - 1].remainingKm),
        );
      }
      final total = RouteWalker([a, mid, b]).totalKm;
      for (final f in fixes) {
        expect(f.traveledKm + f.remainingKm, closeTo(total, 1e-6));
      }
    });

    test('time warp x2 needs about half the ticks', () async {
      final slow = await mover.follow([a, b], speedKmh: 36000).toList();
      final fast = await mover
          .follow([a, b], speedKmh: 36000, timeWarp: () => 2)
          .toList();
      expect(fast.length, lessThan(slow.length * 0.6));
      expect(fast.length, greaterThan(slow.length * 0.4));
      expect(fast.last.point, b);
    });

    test('time warp is read on every tick', () async {
      var warp = 1.0;
      var n = 0;
      final fixes = <MoverFix>[];
      await for (final f in mover.follow(
        [a, b],
        speedKmh: 36000,
        timeWarp: () => warp,
      )) {
        fixes.add(f);
        if (++n == 5) warp = 10;
      }
      // Five slow steps, then ten times faster: far fewer fixes than at x1.
      expect(fixes.length, lessThan(15));
      expect(fixes.last.done, isTrue);
    });

    test('a one point route, or no speed, is done at once', () async {
      final one = await mover.follow([a], speedKmh: 30).toList();
      expect(one, hasLength(1));
      expect(one.single.done, isTrue);
      final still = await mover.follow([a, b], speedKmh: 0).toList();
      expect(still.single.done, isTrue);
    });

    test('cancelling the stream stops the trip', () async {
      final seen = <MoverFix>[];
      final sub = mover.follow([a, b], speedKmh: 36000).listen(seen.add);
      await Future<void>.delayed(const Duration(milliseconds: 30));
      await sub.cancel();
      final count = seen.length;
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(seen.length, count);
      expect(seen.last.done, isFalse);
    });
  });
}
