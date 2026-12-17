import 'package:atg/core/models/demo.dart';
import 'package:atg/core/models/job_models.dart';
import 'package:atg/core/utils/result.dart';
import 'package:atg/features/demo/domain/bot_engine.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_demo.dart';

void main() {
  const order = [
    BotAction.accept,
    BotAction.enRoute,
    BotAction.arrived,
    BotAction.start,
    BotAction.quote,
    BotAction.complete,
  ];

  group('BotEngine', () {
    test('walks the whole job in order and completes it', () async {
      final repo = FakeDemoRepository();
      final steps = <BotAction>[];
      final run = await BotEngine(
        repo: repo,
        wait: (_) async {},
      ).drive('r1', plan: BotPlan.instant, onStep: steps.add);
      expect(run.outcome, BotOutcome.completed);
      expect(run.reached, BotAction.complete);
      expect(repo.calls, order);
      expect(steps, order);
      expect(repo.status, 'completed');
    });

    test('waits the accept delay first, then the step delay', () async {
      final repo = FakeDemoRepository();
      final waits = <Duration>[];
      await BotEngine(repo: repo, wait: (d) async => waits.add(d)).drive(
        'r1',
        plan: const BotPlan(
          acceptDelay: Duration(seconds: 7),
          stepDelay: Duration(seconds: 2),
        ),
      );
      expect(waits.first, const Duration(seconds: 7));
      expect(waits.skip(1).first, const Duration(seconds: 2));
      expect(waits.where((d) => d == const Duration(seconds: 7)), hasLength(1));
    });

    test('hold back: nobody accepts, nothing is called', () async {
      final repo = FakeDemoRepository();
      final run = await BotEngine(
        repo: repo,
        wait: (_) async {},
      ).drive('r1', plan: BotPlan.instant.copyWith(holdBack: true));
      expect(run.outcome, BotOutcome.heldBack);
      expect(repo.calls, isEmpty);
      expect(repo.status, 'searching');
    });

    test('a refused step stops the run and says why', () async {
      final repo = FakeDemoRepository()
        ..refuse[BotAction.arrived] = const Failure(
          FailureKind.invalid,
          'The demo bot acts only for simulated mechanics.',
        );
      final run = await BotEngine(
        repo: repo,
        wait: (_) async {},
      ).drive('r1', plan: BotPlan.instant);
      expect(run.outcome, BotOutcome.failed);
      expect(run.reached, BotAction.enRoute);
      expect(run.message, 'The demo bot acts only for simulated mechanics.');
      expect(repo.calls, [
        BotAction.accept,
        BotAction.enRoute,
        BotAction.arrived,
      ]);
    });

    test(
      'keeps trying to complete until the client accepts the quote',
      () async {
        final repo = FakeDemoRepository(acceptQuoteAfterTries: 3);
        final run = await BotEngine(repo: repo, wait: (_) async {}).drive(
          'r1',
          plan: const BotPlan(
            acceptDelay: Duration.zero,
            stepDelay: Duration.zero,
            pollEvery: Duration(seconds: 2),
            giveUpAfter: Duration(minutes: 1),
          ),
        );
        expect(run.outcome, BotOutcome.completed);
        expect(repo.completeTries, 4);
      },
    );

    test('gives up when the quote is never accepted', () async {
      final repo = FakeDemoRepository(acceptQuoteAfterTries: 1000000);
      final run = await BotEngine(repo: repo, wait: (_) async {}).drive(
        'r1',
        plan: const BotPlan(
          acceptDelay: Duration.zero,
          stepDelay: Duration.zero,
          pollEvery: Duration(seconds: 2),
          giveUpAfter: Duration(seconds: 10),
        ),
      );
      expect(run.outcome, BotOutcome.failed);
      expect(run.message, contains('not accepted the quote'));
      expect(repo.status, 'in_service');
      expect(repo.completeTries, 5);
    });

    test('a fuel order has no quote step and completes at once', () async {
      final repo = FakeDemoRepository(fuel: true);
      final run = await BotEngine(
        repo: repo,
        wait: (_) async {},
      ).drive('r1', plan: BotPlan.instant, fuel: true);
      expect(run.outcome, BotOutcome.completed);
      expect(repo.calls, [
        BotAction.accept,
        BotAction.enRoute,
        BotAction.arrived,
        BotAction.start,
        BotAction.complete,
      ]);
    });

    test('custom quote lines are sent', () async {
      final repo = FakeDemoRepository();
      const items = [QuoteItem(label: 'Tyre swap', qty: 1, price: 300)];
      await BotEngine(
        repo: repo,
        wait: (_) async {},
      ).drive('r1', plan: BotPlan.instant.copyWith(quoteItems: items));
      expect(repo.lastItems, items);
    });

    test('cancel while waiting stops before the next call', () async {
      final repo = FakeDemoRepository();
      late BotEngine engine;
      var waits = 0;
      engine = BotEngine(
        repo: repo,
        wait: (_) async {
          // The third wait is the one before `arrived`.
          if (++waits == 3) engine.cancel();
        },
      );
      final run = await engine.drive('r1', plan: BotPlan.instant);
      expect(run.outcome, BotOutcome.cancelled);
      expect(repo.calls, [BotAction.accept, BotAction.enRoute]);
      expect(run.reached, BotAction.enRoute);
      expect(engine.isCancelled, isTrue);
    });

    test('the trip runs between en route and arrived', () async {
      final repo = FakeDemoRepository();
      final seen = <String>[];
      await BotEngine(
        repo: repo,
        wait: (_) async {},
        travel: (id, cancelled) async {
          seen.add('${repo.calls.length}:${repo.status}:$id');
        },
      ).drive('r9', plan: BotPlan.instant);
      expect(seen, ['2:en_route:r9']);
    });

    test('cancelling during the trip means the bot never arrives', () async {
      final repo = FakeDemoRepository();
      late BotEngine engine;
      engine = BotEngine(
        repo: repo,
        wait: (_) async {},
        travel: (id, cancelled) async => engine.cancel(),
      );
      final run = await engine.drive('r1', plan: BotPlan.instant);
      expect(run.outcome, BotOutcome.cancelled);
      expect(repo.calls, [BotAction.accept, BotAction.enRoute]);
    });

    test('two jobs in a row behave the same', () async {
      for (var i = 0; i < 2; i++) {
        final repo = FakeDemoRepository();
        final run = await BotEngine(
          repo: repo,
          wait: (_) async {},
        ).drive('r$i', plan: BotPlan.instant);
        expect(run.outcome, BotOutcome.completed, reason: 'run $i');
        expect(repo.calls, order, reason: 'run $i');
      }
    });

    test('the three speeds are ordered fast < normal < slow', () {
      expect(BotPlan.fast.stepDelay < BotPlan.normal.stepDelay, isTrue);
      expect(BotPlan.normal.stepDelay < BotPlan.slow.stepDelay, isTrue);
      expect(BotPlan.fast.acceptDelay < BotPlan.slow.acceptDelay, isTrue);
    });
  });
}
