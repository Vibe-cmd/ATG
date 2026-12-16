import 'package:atg/core/services/providers.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Scrollable;
import 'package:latlong2/latlong.dart';

import '../helpers/app_harness.dart';
import 'phase3_flow_test.dart' show clientHarness, containerOf, go;

void main() {
  group('fuel stations', () {
    testWidgets(
      'Home’s Fuel tile opens the list, petrol first, nearest first',
      (tester) async {
        await clientHarness(tester);
        await tester.tap(find.text('Fuel'));
        await AppHarness.settle(tester);
        expect(find.text('Fuel stations'), findsOneWidget);
        expect(find.text('Test Pump Near'), findsOneWidget);
        expect(find.text('Test Pump Far'), findsOneWidget);
        expect(find.text('Test CNG Station'), findsNothing);
        final near = tester.getTopLeft(find.text('Test Pump Near')).dy;
        final far = tester.getTopLeft(find.text('Test Pump Far')).dy;
        expect(near, lessThan(far));
        await AppHarness.unmount(tester);
      },
    );

    testWidgets('each filter shows only what it sells', (tester) async {
      await clientHarness(tester);
      await go(tester, '/fuel/stations');

      await tester.tap(find.text('Diesel'));
      await AppHarness.settle(tester);
      expect(find.text('Test Pump Near'), findsOneWidget);
      expect(find.text('Test Pump Far'), findsNothing);

      await tester.tap(find.text('CNG'));
      await AppHarness.settle(tester);
      expect(find.text('Test CNG Station'), findsOneWidget);
      expect(find.text('Test Pump Near'), findsNothing);

      await tester.tap(find.text('EV'));
      await AppHarness.settle(tester);
      expect(find.text('Test Charger'), findsOneWidget);
      expect(find.text('Test CNG Station'), findsNothing);
      await AppHarness.unmount(tester);
    });

    testWidgets('?fuel=cng starts on the CNG filter (the chatbot link)', (
      tester,
    ) async {
      await clientHarness(tester);
      await go(tester, '/fuel/stations?fuel=cng');
      expect(find.text('Test CNG Station'), findsOneWidget);
      expect(find.text('Test Pump Near'), findsNothing);
      await AppHarness.unmount(tester);
    });

    testWidgets('tapping a station shows the route, Clear removes it', (
      tester,
    ) async {
      await clientHarness(tester);
      await go(tester, '/fuel/stations');
      await tester.tap(find.text('Test Pump Near'));
      await AppHarness.settle(tester);
      // The demo profile routes in a straight line, so the time is an estimate.
      expect(find.textContaining('~'), findsWidgets);
      expect(find.text('Clear'), findsOneWidget);
      await tester.tap(find.text('Clear'));
      await AppHarness.settle(tester);
      expect(find.text('Clear'), findsNothing);
      await AppHarness.unmount(tester);
    });

    testWidgets('nothing near offers a wider search', (tester) async {
      await clientHarness(tester);
      // Katraj: about 14 km from the sample stations.
      containerOf(tester)
          .read(simLocationServiceProvider)
          .setPosition(const LatLng(18.4575, 73.8677));
      await go(tester, '/fuel/stations');
      expect(find.text('No Petrol stations within 10 km'), findsOneWidget);
      await tester.tap(find.text('Search wider'));
      await AppHarness.settle(tester);
      expect(find.text('Test Pump Near'), findsOneWidget);
      expect(find.text('Search wider'), findsNothing);
      await AppHarness.unmount(tester);
    });

    testWidgets('the OpenStreetMap credit is on the screen', (tester) async {
      await clientHarness(tester);
      await go(tester, '/fuel/stations');
      await tester.scrollUntilVisible(
        find.textContaining('Map data © OpenStreetMap contributors'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        find.textContaining('Map data © OpenStreetMap contributors'),
        findsOneWidget,
      );
      await AppHarness.unmount(tester);
    });

    testWidgets('the chatbot CNG path ends on the CNG pumps', (tester) async {
      await clientHarness(tester);
      await go(tester, '/chatbot?start=out_of_fuel');
      await tester.tap(find.text('CNG'));
      await AppHarness.settle(tester);
      await tester.tap(find.text('Show CNG pumps'));
      await AppHarness.settle(tester);
      await tester.tap(find.text('Show fuel stations'));
      await AppHarness.settle(tester);
      expect(find.text('Test CNG Station'), findsOneWidget);
      await AppHarness.unmount(tester);
    });
  });
}
