import 'dart:async';

import '../../../core/models/demo.dart';
import '../../../core/models/job_models.dart';
import '../../../core/services/demo_repository.dart';
import '../../../core/utils/result.dart';

/// How the demo bot behaves: how long it takes between steps, and whether it
/// takes the job at all.
class BotPlan {
  const BotPlan({
    this.acceptDelay = const Duration(seconds: 4),
    this.stepDelay = const Duration(seconds: 3),
    this.pollEvery = const Duration(seconds: 2),
    this.giveUpAfter = const Duration(minutes: 5),
    this.holdBack = false,
    this.quoteItems,
  });

  /// Wait before the bot accepts (the "mechanic is reading the card" pause).
  final Duration acceptDelay;

  /// Wait before every later step.
  final Duration stepDelay;

  /// How often `complete` is tried while the client has not accepted the quote.
  final Duration pollEvery;

  /// How long the bot waits for the client's quote answer before it stops.
  final Duration giveUpAfter;

  /// Nobody accepts: the bot never takes the job (the "Nobody accepts" scene).
  final bool holdBack;

  /// The bill the bot sends; null means the server's default two lines.
  final List<QuoteItem>? quoteItems;

  /// Three speeds for the Director: quick for a short demo, slow for a calm one.
  static const fast = BotPlan(
    acceptDelay: Duration(seconds: 2),
    stepDelay: Duration(seconds: 1),
  );
  static const normal = BotPlan();
  static const slow = BotPlan(
    acceptDelay: Duration(seconds: 8),
    stepDelay: Duration(seconds: 6),
  );

  /// No waiting at all, for tests.
  static const instant = BotPlan(
    acceptDelay: Duration.zero,
    stepDelay: Duration.zero,
    pollEvery: Duration(milliseconds: 10),
    giveUpAfter: Duration(milliseconds: 100),
  );

  BotPlan copyWith({
    Duration? acceptDelay,
    Duration? stepDelay,
    bool? holdBack,
    List<QuoteItem>? quoteItems,
  }) => BotPlan(
    acceptDelay: acceptDelay ?? this.acceptDelay,
    stepDelay: stepDelay ?? this.stepDelay,
    pollEvery: pollEvery,
    giveUpAfter: giveUpAfter,
    holdBack: holdBack ?? this.holdBack,
    quoteItems: quoteItems ?? this.quoteItems,
  );
}

enum BotOutcome {
  /// The bot took the job through to the end.
  completed,

  /// The plan said nobody accepts; nothing was done.
  heldBack,

  /// [BotEngine.cancel] was called (the request ended, or the Director turned
  /// the bots off).
  cancelled,

  /// A step was refused; [BotRun.message] says why.
  failed,
}

class BotRun {
  const BotRun(this.outcome, {this.reached, this.message});

  final BotOutcome outcome;

  /// The last step that worked.
  final BotAction? reached;

  /// Why it failed, in words that are safe to show.
  final String? message;
}

/// Drives one simulated mechanic through a job: accept, en route, arrived,
/// start, quote, complete. Every step is a `demo_bot_act` call, so the server
/// still applies every rule. Time comes in through [wait] so tests run at once.
class BotEngine {
  BotEngine({
    required this.repo,
    Future<void> Function(Duration)? wait,
    this.travel,
  }) : _wait = wait ?? ((d) => Future<void>.delayed(d));

  final DemoRepository repo;
  final Future<void> Function(Duration) _wait;

  /// Runs while the bot is en route (a simulated drive broadcast to the
  /// client's map). It must return when [cancelled] turns true or the trip is
  /// over. Null means the bot just waits.
  final Future<void> Function(String requestId, bool Function() cancelled)?
  travel;

  bool _cancelled = false;
  bool get isCancelled => _cancelled;

  /// Stops after the step in progress.
  void cancel() => _cancelled = true;

  Future<BotRun> drive(
    String requestId, {
    BotPlan plan = BotPlan.normal,
    bool fuel = false,
    void Function(BotAction step)? onStep,
  }) async {
    if (plan.holdBack) return const BotRun(BotOutcome.heldBack);

    BotAction? reached;

    Future<BotRun?> step(
      BotAction action,
      Duration before, {
      List<QuoteItem>? items,
    }) async {
      await _wait(before);
      if (_cancelled) return BotRun(BotOutcome.cancelled, reached: reached);
      final result = await repo.botAct(requestId, action, items: items);
      if (result case Err(:final failure)) {
        return BotRun(
          BotOutcome.failed,
          reached: reached,
          message: failure.message,
        );
      }
      reached = action;
      onStep?.call(action);
      return null;
    }

    var run = await step(BotAction.accept, plan.acceptDelay);
    if (run != null) return run;

    run = await step(BotAction.enRoute, plan.stepDelay);
    if (run != null) return run;

    final drive = travel;
    if (drive != null) {
      await drive(requestId, () => _cancelled);
    } else {
      await _wait(plan.stepDelay);
    }
    if (_cancelled) return BotRun(BotOutcome.cancelled, reached: reached);

    run = await step(BotAction.arrived, Duration.zero);
    if (run != null) return run;
    run = await step(BotAction.start, plan.stepDelay);
    if (run != null) return run;

    if (!fuel) {
      run = await step(BotAction.quote, plan.stepDelay, items: plan.quoteItems);
      if (run != null) return run;
    }

    // The client has to accept the quote before the job can be completed, so
    // `complete` is tried until it works (or the wait runs out).
    var waited = Duration.zero;
    String? lastMessage;
    while (true) {
      await _wait(fuel ? plan.stepDelay : plan.pollEvery);
      if (_cancelled) return BotRun(BotOutcome.cancelled, reached: reached);
      final result = await repo.botAct(requestId, BotAction.complete);
      if (result is Ok<void>) {
        reached = BotAction.complete;
        onStep?.call(BotAction.complete);
        return BotRun(BotOutcome.completed, reached: reached);
      }
      lastMessage = result.failureOrNull?.message;
      waited += plan.pollEvery;
      if (fuel || waited >= plan.giveUpAfter) {
        return BotRun(
          BotOutcome.failed,
          reached: reached,
          message: lastMessage ?? 'The job was not completed.',
        );
      }
    }
  }
}
