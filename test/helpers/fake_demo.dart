import 'package:atg/core/models/demo.dart';
import 'package:atg/core/models/job_models.dart';
import 'package:atg/core/models/request_models.dart';
import 'package:atg/core/services/demo_repository.dart';
import 'package:atg/core/utils/result.dart';

import 'fake_jobs.dart';
import 'fake_requests.dart';
import 'fakes.dart';

/// `demo_bot_act`, `demo_seed` and `demo_reset` in memory, with the same
/// ordering rules the database enforces (searching, accepted, en route,
/// arrived, in service, completed; a quote only in service; complete only after
/// the client accepted the quote, except for a fuel order).
class FakeDemoRepository implements DemoRepository {
  FakeDemoRepository({this.fuel = false, this.acceptQuoteAfterTries = 0});

  final bool fuel;

  /// Number of `complete` tries that fail before the "client" accepts the quote.
  final int acceptQuoteAfterTries;

  String status = 'searching';
  bool quoteSent = false;
  bool quoteAccepted = false;
  List<QuoteItem>? lastItems;
  int completeTries = 0;
  final calls = <BotAction>[];

  /// A step that the server will refuse, with the words it would use.
  final refuse = <BotAction, Failure>{};

  int seeds = 0;
  int resets = 0;
  Failure? resetFailure;
  Failure? seedFailure;

  @override
  Future<Result<DemoSeedResult>> seed() async {
    final f = seedFailure;
    if (f != null) return Err(f);
    seeds++;
    return const Ok(DemoSeedResult(bots: 14, accounts: 4));
  }

  @override
  Future<Result<DemoResetResult>> reset() async {
    final f = resetFailure;
    if (f != null) return Err(f);
    resets++;
    status = 'searching';
    quoteSent = false;
    quoteAccepted = false;
    completeTries = 0;
    return const Ok(DemoResetResult(requests: 1));
  }

  Result<void> _no(String why) => Err(Failure(FailureKind.invalid, why));

  /// Why [action] is not allowed now, or null.
  String? _blocked(BotAction action) {
    const wrongStep = 'That is not a valid next step for this job.';
    switch (action) {
      case BotAction.accept:
        return status == 'searching'
            ? null
            : 'This request is no longer searching.';
      case BotAction.enRoute:
        return status == 'accepted' ? null : wrongStep;
      case BotAction.arrived:
        return status == 'en_route' ? null : wrongStep;
      case BotAction.start:
        return status == 'arrived' ? null : 'Mark yourself as arrived first.';
      case BotAction.quote:
        if (fuel) {
          return 'A fuel delivery has a fixed price. No quote is needed.';
        }
        return status == 'in_service'
            ? null
            : 'Start the job before you send a quote.';
      case BotAction.complete:
        if (status != 'in_service') {
          return wrongStep;
        }
        if (!fuel) {
          completeTries++;
          if (completeTries > acceptQuoteAfterTries) {
            quoteAccepted = true;
          }
          if (!quoteAccepted) {
            return 'The client has not accepted the quote yet.';
          }
        } else {
          completeTries++;
        }
        return null;
    }
  }

  @override
  Future<Result<void>> botAct(
    String requestId,
    BotAction action, {
    List<QuoteItem>? items,
  }) async {
    calls.add(action);
    final refused = refuse[action];
    if (refused != null) {
      return Err(refused);
    }
    final why = _blocked(action);
    if (why != null) {
      return _no(why);
    }
    switch (action) {
      case BotAction.accept:
        status = 'accepted';
      case BotAction.enRoute:
        status = 'en_route';
      case BotAction.arrived:
        status = 'arrived';
      case BotAction.start:
        status = 'in_service';
      case BotAction.quote:
        quoteSent = true;
        lastItems = items;
      case BotAction.complete:
        status = 'completed';
    }
    return const Ok(null);
  }
}

/// The bot driving the existing in-memory request and job engine, for the
/// widget tests that run a whole job. Like the real function, it acts as the
/// mechanic who holds the job for the length of one step, then gives the
/// caller back.
class BridgedDemoRepository extends FakeDemoRepository {
  BridgedDemoRepository(this.backend, this.requests, this.jobs);

  final FakeBackend backend;
  final FakeRequestRepository requests;
  final FakeJobRepository jobs;

  /// Every request the bot completed.
  final completed = <String>[];

  Future<Result<void>> _asMechanic(
    String requestId,
    Future<Result<void>> Function() step,
  ) async {
    final mechanic = requests.requestById(requestId)?.mechanicId;
    if (mechanic == null) {
      return const Err(
        Failure(FailureKind.invalid, 'Nobody has accepted yet.'),
      );
    }
    final caller = backend.currentUserId;
    backend.currentUserId = mechanic;
    try {
      return await step();
    } finally {
      backend.currentUserId = caller;
    }
  }

  @override
  Future<Result<void>> botAct(
    String requestId,
    BotAction action, {
    List<QuoteItem>? items,
  }) async {
    calls.add(action);
    switch (action) {
      case BotAction.accept:
        return requests.botAccept(requestId);
      case BotAction.enRoute:
        return _asMechanic(
          requestId,
          () => jobs.setStatus(requestId, RequestStatus.enRoute),
        );
      case BotAction.arrived:
        return _asMechanic(
          requestId,
          () => jobs.setStatus(requestId, RequestStatus.arrived),
        );
      case BotAction.start:
        return _asMechanic(requestId, () async {
          final r = await jobs.verifyStartCode(
            requestId,
            requests.startCodeOf(requestId)!,
          );
          return r.when(
            ok: (v) => v.ok
                ? const Ok(null)
                : const Err(
                    Failure(FailureKind.invalid, 'Start code refused.'),
                  ),
            err: Err.new,
          );
        });
      case BotAction.quote:
        return _asMechanic(
          requestId,
          () => jobs.proposeQuote(
            requestId,
            items ??
                const [
                  QuoteItem(label: 'Labour', qty: 1, price: 350),
                  QuoteItem(label: 'Parts and materials', qty: 1, price: 250),
                ],
          ),
        );
      case BotAction.complete:
        final done = await _asMechanic(
          requestId,
          () => jobs.setStatus(requestId, RequestStatus.completed),
        );
        if (done is Ok<void>) completed.add(requestId);
        return done;
    }
  }
}
