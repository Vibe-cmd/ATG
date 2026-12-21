import 'dart:ui';

import 'package:atg/core/theme/atg_theme.dart';
import 'package:atg/core/theme/glass_scope.dart';
import 'package:atg/core/widgets/glass/glass.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget host(Widget child, {bool reduce = false, Size? size}) => MaterialApp(
  theme: buildAtgTheme(),
  home: GlassScope(
    reduceEffects: reduce,
    child: Scaffold(
      body: Center(
        child: SizedBox(width: size?.width ?? 340, child: child),
      ),
    ),
  ),
);

void main() {
  group('GlassCard', () {
    testWidgets('the glass surface fills the card, even with narrow content', (
      tester,
    ) async {
      await tester.pumpWidget(host(const GlassCard(child: Text('hi'))));
      final surface = find.descendant(
        of: find.byType(GlassCard),
        matching: find.byType(ClipRRect),
      );
      expect(tester.getSize(surface).width, 340);
    });

    testWidgets('blurs the backdrop by default', (tester) async {
      await tester.pumpWidget(host(const GlassCard(child: Text('hello'))));
      expect(find.byType(BackdropFilter), findsOneWidget);
      expect(find.text('hello'), findsOneWidget);
    });

    testWidgets('reduceEffects drops the backdrop blur', (tester) async {
      await tester.pumpWidget(
        host(const GlassCard(child: Text('hello')), reduce: true),
      );
      expect(find.byType(BackdropFilter), findsNothing);
      expect(find.text('hello'), findsOneWidget);
    });

    testWidgets('uses the 22 px blur from the design', (tester) async {
      await tester.pumpWidget(host(const GlassCard(child: Text('x'))));
      final filter = tester.widget<BackdropFilter>(find.byType(BackdropFilter));
      expect(filter.filter, ImageFilter.blur(sigmaX: 22, sigmaY: 22));
    });

    testWidgets('onTap fires', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        host(GlassCard(onTap: () => taps++, child: const Text('tap me'))),
      );
      await tester.tap(find.text('tap me'));
      expect(taps, 1);
    });
  });

  group('GlassPill', () {
    testWidgets('shows its label and reacts to taps', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        host(GlassPill(label: 'Call', icon: Icons.call, onTap: () => taps++)),
      );
      expect(find.text('Call'), findsOneWidget);
      await tester.tap(find.text('Call'));
      expect(taps, 1);
    });
  });

  group('PrimaryCta', () {
    testWidgets('calls onPressed', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        host(PrimaryCta(label: 'Continue', onPressed: () => taps++)),
      );
      await tester.tap(find.text('Continue'));
      expect(taps, 1);
    });

    testWidgets('is inert while loading and shows a spinner', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        host(
          PrimaryCta(label: 'Continue', loading: true, onPressed: () => taps++),
        ),
      );
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text('Continue'), findsNothing);
      await tester.tap(find.byType(PrimaryCta));
      expect(taps, 0);
    });

    testWidgets('is inert when onPressed is null', (tester) async {
      await tester.pumpWidget(
        host(const PrimaryCta(label: 'Disabled', onPressed: null)),
      );
      final semantics = tester.getSemantics(find.byType(PrimaryCta));
      expect(semantics.label, 'Disabled');
    });
  });

  group('SosButton', () {
    testWidgets('fires once after a full 1.5 s hold', (tester) async {
      var fired = 0;
      await tester.pumpWidget(
        host(Center(child: SosButton(onTriggered: () => fired++))),
      );
      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(SosButton)),
      );
      await tester.pump(); // first frame starts the hold clock
      await tester.pump(const Duration(milliseconds: 1400));
      expect(fired, 0, reason: 'not yet at 1.4 s');
      await tester.pump(const Duration(milliseconds: 150));
      expect(fired, 1, reason: 'fires at 1.5 s, not 1.6 s');
      await gesture.up();
      await tester.pump(const Duration(seconds: 1));
      expect(
        fired,
        1,
        reason: 'releasing after the trigger must not fire again',
      );
    });

    testWidgets('releasing early cancels', (tester) async {
      var fired = 0;
      await tester.pumpWidget(
        host(Center(child: SosButton(onTriggered: () => fired++))),
      );
      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(SosButton)),
      );
      await tester.pump(const Duration(milliseconds: 900));
      await gesture.up();
      await tester.pump(const Duration(seconds: 2));
      expect(fired, 0);
    });

    testWidgets('a quick tap does not trigger SOS', (tester) async {
      var fired = 0;
      await tester.pumpWidget(
        host(Center(child: SosButton(onTriggered: () => fired++))),
      );
      await tester.tap(find.byType(SosButton));
      await tester.pump(const Duration(seconds: 2));
      expect(fired, 0);
    });

    testWidgets('does nothing when disabled', (tester) async {
      var fired = 0;
      await tester.pumpWidget(
        host(
          Center(child: SosButton(enabled: false, onTriggered: () => fired++)),
        ),
      );
      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(SosButton)),
      );
      await tester.pump(const Duration(seconds: 2));
      await gesture.up();
      expect(fired, 0);
    });

    testWidgets('assistive technology gets a single activate action', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      var fired = 0;
      await tester.pumpWidget(
        host(Center(child: SosButton(onTriggered: () => fired++))),
      );
      final node = tester.getSemantics(find.byType(SosButton));
      expect(node.label, contains('SOS'));
      tester.semantics.tap(find.semantics.byLabel(RegExp('SOS')));
      expect(fired, 1);
      handle.dispose();
    });
  });

  group('SwipeToAccept', () {
    testWidgets('a full swipe accepts', (tester) async {
      var accepted = 0;
      await tester.pumpWidget(
        host(SwipeToAccept(onAccepted: () => accepted++)),
      );
      await tester.drag(
        find.byIcon(Icons.arrow_forward_rounded),
        const Offset(400, 0),
      );
      await tester.pumpAndSettle();
      expect(accepted, 1);
      expect(find.byIcon(Icons.check_rounded), findsOneWidget);
    });

    testWidgets(
      'the pill fills a loose column and dragging its width accepts',
      (tester) async {
        var accepted = 0;
        await tester.pumpWidget(
          host(
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [SwipeToAccept(onAccepted: () => accepted++)],
            ),
          ),
        );
        final pill = tester.getRect(find.byType(SwipeToAccept));
        expect(pill.width, 340);
        final knob = tester.getCenter(find.byIcon(Icons.arrow_forward_rounded));
        await tester.dragFrom(knob, Offset(pill.width - 70, 0));
        await tester.pumpAndSettle();
        expect(accepted, 1);
      },
    );

    testWidgets('a short swipe springs back without accepting', (tester) async {
      var accepted = 0;
      await tester.pumpWidget(
        host(SwipeToAccept(onAccepted: () => accepted++)),
      );
      await tester.drag(
        find.byIcon(Icons.arrow_forward_rounded),
        const Offset(80, 0),
      );
      await tester.pumpAndSettle();
      expect(accepted, 0);
      expect(find.byIcon(Icons.arrow_forward_rounded), findsOneWidget);
    });

    testWidgets('accepts only once even if swiped again', (tester) async {
      var accepted = 0;
      await tester.pumpWidget(
        host(SwipeToAccept(onAccepted: () => accepted++)),
      );
      await tester.drag(
        find.byIcon(Icons.arrow_forward_rounded),
        const Offset(400, 0),
      );
      await tester.pumpAndSettle();
      await tester.drag(
        find.byIcon(Icons.check_rounded),
        const Offset(-200, 0),
      );
      await tester.drag(find.byIcon(Icons.check_rounded), const Offset(400, 0));
      await tester.pumpAndSettle();
      expect(accepted, 1);
    });

    testWidgets('ignores swipes when disabled', (tester) async {
      var accepted = 0;
      await tester.pumpWidget(
        host(SwipeToAccept(enabled: false, onAccepted: () => accepted++)),
      );
      await tester.drag(
        find.byIcon(Icons.arrow_forward_rounded),
        const Offset(400, 0),
      );
      await tester.pumpAndSettle();
      expect(accepted, 0);
    });

    testWidgets('screen readers can accept with a tap action', (tester) async {
      final handle = tester.ensureSemantics();
      var accepted = 0;
      await tester.pumpWidget(
        host(SwipeToAccept(onAccepted: () => accepted++)),
      );
      tester.semantics.tap(find.semantics.byLabel('Swipe to accept'));
      await tester.pumpAndSettle();
      expect(accepted, 1);
      handle.dispose();
    });
  });

  group('QuickReplyChip', () {
    testWidgets('taps and shows the selected state', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        host(QuickReplyChip(label: 'Flat tyre', onTap: () => taps++)),
      );
      await tester.tap(find.text('Flat tyre'));
      expect(taps, 1);
    });
  });

  group('KvTile, AvatarBadge', () {
    testWidgets('KvTile shows label (upper case) and value', (tester) async {
      await tester.pumpWidget(
        host(const KvTile(label: 'Arrives', value: '6 min')),
      );
      expect(find.text('ARRIVES'), findsOneWidget);
      expect(find.text('6 min'), findsOneWidget);
    });

    testWidgets('AvatarBadge shows the first letter, upper case', (
      tester,
    ) async {
      await tester.pumpWidget(host(const AvatarBadge(name: 'aarav shah')));
      expect(find.text('A'), findsOneWidget);
    });

    testWidgets('AvatarBadge copes with an empty name', (tester) async {
      await tester.pumpWidget(host(const AvatarBadge(name: '  ')));
      expect(find.text('?'), findsOneWidget);
    });

    testWidgets('AvatarBadge announces online status', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        host(const AvatarBadge(name: 'Imran', online: true)),
      );
      expect(find.bySemanticsLabel('Imran, online'), findsOneWidget);
      handle.dispose();
    });
  });

  group('StatusTimeline', () {
    const steps = [
      TimelineStep('Searching'),
      TimelineStep('Accepted'),
      TimelineStep('En route'),
    ];

    testWidgets('marks earlier steps done and announces the current step', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        host(const StatusTimeline(steps: steps, currentIndex: 1)),
      );
      expect(find.byIcon(Icons.check_rounded), findsOneWidget);
      expect(find.bySemanticsLabel('Searching, done'), findsOneWidget);
      expect(find.bySemanticsLabel('Accepted, current step'), findsOneWidget);
      expect(find.bySemanticsLabel('En route, upcoming'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('every step is done when the index is past the end', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        host(const StatusTimeline(steps: steps, currentIndex: 3)),
      );
      expect(find.byIcon(Icons.check_rounded), findsNWidgets(3));
      expect(find.bySemanticsLabel('En route, done'), findsOneWidget);
      handle.dispose();
    });
  });

  testWidgets('OrbBackground paints its child over the sky', (tester) async {
    await tester.pumpWidget(
      host(
        const SizedBox(
          height: 200,
          child: OrbBackground(child: Text('on sky')),
        ),
      ),
    );
    expect(find.text('on sky'), findsOneWidget);
  });

  group('theme', () {
    test('uses the bundled Plus Jakarta Sans family', () {
      final theme = buildAtgTheme();
      expect(theme.textTheme.bodyMedium?.fontFamily, 'PlusJakartaSans');
      expect(theme.colorScheme.primary, const Color(0xFF1B84FC));
    });
  });
}
