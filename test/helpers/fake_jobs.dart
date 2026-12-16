import 'dart:async';

import 'package:atg/core/models/job_models.dart';
import 'package:atg/core/models/request_models.dart';
import 'package:atg/core/services/job_repository.dart';
import 'package:atg/core/services/payment_service.dart';
import 'package:atg/core/utils/result.dart';
import 'package:latlong2/latlong.dart';

import 'fake_requests.dart';
import 'fakes.dart';

Result<T> _no<T>(String message) => Err(Failure(FailureKind.invalid, message));

/// The job rules of migrations 0007 and 0008 in memory: status steps, the
/// start code with its lock, chat while the job is active, one live quote,
/// one payment per job, one review per job. The SQL tests are the real proof;
/// this keeps the screens honest about the same behaviour.
class FakeJobRepository implements JobRepository {
  FakeJobRepository(this.backend, this.requests);

  final FakeBackend backend;
  final FakeRequestRepository requests;

  final messages = <ChatMessage>[];
  final quotes = <Quote>[];
  final payments = <PaymentRecord>[];
  final reviews = <String, ({int rating, String? comment})>{};
  final _attempts = <String, int>{};
  final _changes = StreamController<void>.broadcast();
  int _n = 0;

  /// Positions the mechanic's trip saved (every 15 s in the app).
  final saved = <LatLng>[];
  Failure? nextSendFailure;

  String get _uid => backend.currentUserId!;
  void _notify() => _changes.add(null);

  Stream<T> _stream<T>(T Function() read) async* {
    yield read();
    yield* _changes.stream.map((_) => read());
  }

  ServiceRequest? _req(String id) => requests.requestById(id);

  // Status ---------------------------------------------------------------

  @override
  Future<Result<void>> setStatus(String requestId, RequestStatus status) async {
    final r = _req(requestId);
    if (r == null) return _no('We could not find that request.');
    final isMechanic = r.mechanicId == _uid;
    final ok = switch (status) {
      RequestStatus.enRoute => isMechanic && r.status == RequestStatus.accepted,
      RequestStatus.arrived => isMechanic && r.status == RequestStatus.enRoute,
      RequestStatus.completed =>
        isMechanic &&
            r.status == RequestStatus.inService &&
            _canComplete(requestId),
      _ => false,
    };
    if (!ok) {
      if (status == RequestStatus.completed && !_canComplete(requestId)) {
        return _no('The client has not accepted your quote yet.');
      }
      return _no('That step is not allowed right now.');
    }
    if (status == RequestStatus.completed && r.fuel != null) {
      // A fuel order is billed at the price shown when it was ordered.
      final f = r.fuel!;
      final rate = (f.amount / f.litres);
      quotes.add(
        Quote(
          id: 'quote-${_n++}',
          requestId: requestId,
          items: [
            QuoteItem(
              label: '${f.fuel.label} (${f.litres} L)',
              qty: f.litres,
              price: rate,
            ),
          ],
          total: f.amount,
          status: QuoteStatus.accepted,
          createdAt: DateTime.now(),
        ),
      );
    }
    requests.moveTo(requestId, status);
    _notify();
    return const Ok(null);
  }

  bool _canComplete(String requestId) {
    if (_req(requestId)?.isFuelDelivery ?? false) return true;
    final live = _liveQuote(requestId);
    return live == null || live.isAccepted;
  }

  Quote? _liveQuote(String requestId) {
    Quote? found;
    for (final q in quotes) {
      if (q.requestId == requestId) found = q;
    }
    return found;
  }

  // Start code -----------------------------------------------------------

  @override
  Future<Result<StartCodeResult>> verifyStartCode(
    String requestId,
    String code,
  ) async {
    final r = _req(requestId);
    if (r == null || r.mechanicId != _uid) {
      return _no('Only the assigned mechanic can start the job.');
    }
    if (r.status != RequestStatus.arrived) {
      return _no('Mark yourself arrived before starting the job.');
    }
    if (code == requests.startCodeOf(requestId)) {
      requests.moveTo(requestId, RequestStatus.inService);
      _notify();
      return const Ok(StartCodeResult(ok: true));
    }
    final n = (_attempts[requestId] ?? 0) + 1;
    _attempts[requestId] = n;
    if (n >= 5) {
      _attempts[requestId] = 0;
      return const Ok(StartCodeResult(ok: false, lockedSeconds: 60));
    }
    return Ok(StartCodeResult(ok: false, attemptsLeft: 5 - n));
  }

  @override
  Future<Result<String?>> startCode(String requestId) async =>
      Ok(requests.startCodeOf(requestId));

  @override
  Future<Result<void>> savePosition(LatLng point) async {
    saved.add(point);
    return const Ok(null);
  }

  // Chat -----------------------------------------------------------------

  @override
  Stream<List<ChatMessage>> watchMessages(String requestId) => _stream(
    () => [
      for (final m in messages)
        if (m.requestId == requestId) m,
    ],
  );

  /// A message from the other party, as if it arrived over realtime.
  void incoming(String requestId, String senderId, String body) {
    messages.add(
      ChatMessage(
        id: 'msg-${_n++}',
        requestId: requestId,
        senderId: senderId,
        body: body,
        sentAt: DateTime.now(),
      ),
    );
    _notify();
  }

  @override
  Future<Result<void>> sendMessage(String requestId, String body) async {
    final failure = nextSendFailure;
    if (failure != null) {
      nextSendFailure = null;
      return Err(failure);
    }
    final r = _req(requestId);
    if (r == null || (r.clientId != _uid && r.mechanicId != _uid)) {
      return _no('You are not part of this job.');
    }
    if (!r.status.isAssigned) return _no('Chat is closed for this job.');
    final text = body.trim();
    if (text.isEmpty || text.length > 1000) {
      return _no('A message is 1 to 1000 characters.');
    }
    incoming(requestId, _uid, text);
    return const Ok(null);
  }

  @override
  Future<Result<void>> markRead(String requestId) async {
    for (var i = 0; i < messages.length; i++) {
      final m = messages[i];
      if (m.requestId == requestId && m.senderId != _uid && !m.isRead) {
        messages[i] = ChatMessage(
          id: m.id,
          requestId: m.requestId,
          senderId: m.senderId,
          body: m.body,
          sentAt: m.sentAt,
          readAt: DateTime.now(),
        );
      }
    }
    _notify();
    return const Ok(null);
  }

  // Quotes ---------------------------------------------------------------

  @override
  Stream<Quote?> watchQuote(String requestId) =>
      _stream(() => _liveQuote(requestId));

  @override
  Future<Result<void>> proposeQuote(
    String requestId,
    List<QuoteItem> items,
  ) async {
    final r = _req(requestId);
    if (r == null || r.mechanicId != _uid) {
      return _no('Only the assigned mechanic can send a quote.');
    }
    if (r.isFuelDelivery) {
      return _no('A fuel delivery has a fixed price. No quote is needed.');
    }
    if (r.status != RequestStatus.inService) {
      return _no('Start the job before sending a quote.');
    }
    final live = _liveQuote(requestId);
    if (live != null && live.isAccepted) {
      return _no('The client already accepted a quote.');
    }
    final next = Quote(
      id: live != null && live.isProposed ? live.id : 'quote-${_n++}',
      requestId: requestId,
      items: items,
      total: quoteTotal(items),
      status: QuoteStatus.proposed,
      createdAt: DateTime.now(),
    );
    if (live != null && live.isProposed) quotes.remove(live);
    quotes.add(next);
    _notify();
    return const Ok(null);
  }

  @override
  Future<Result<void>> respondQuote(
    String quoteId, {
    required bool accept,
  }) async {
    final i = quotes.indexWhere((q) => q.id == quoteId);
    if (i < 0) return _no('We could not find that quote.');
    final q = quotes[i];
    final r = _req(q.requestId);
    if (r == null || r.clientId != _uid) {
      return _no('Only the client can answer a quote.');
    }
    if (!q.isProposed) return _no('This quote was already answered.');
    quotes[i] = Quote(
      id: q.id,
      requestId: q.requestId,
      items: q.items,
      total: q.total,
      status: accept ? QuoteStatus.accepted : QuoteStatus.rejected,
      createdAt: q.createdAt,
    );
    _notify();
    return const Ok(null);
  }

  // Payment and review ---------------------------------------------------

  PaymentRecord? _payment(String requestId) {
    for (final p in payments) {
      if (p.requestId == requestId) return p;
    }
    return null;
  }

  @override
  Stream<PaymentRecord?> watchPayment(String requestId) =>
      _stream(() => _payment(requestId));

  @override
  Future<Result<void>> pay(
    String requestId,
    PayMethod method,
    String receiptNo,
  ) async {
    final r = _req(requestId);
    if (r == null || r.clientId != _uid) {
      return _no('Only the client can pay for this job.');
    }
    if (r.status != RequestStatus.completed) {
      return _no('The job is not finished yet.');
    }
    if (_payment(requestId) != null) return _no('This job is already paid.');
    final q = _liveQuote(requestId);
    if (q == null || !q.isAccepted) return _no('There is nothing to pay.');
    payments.add(
      PaymentRecord(
        id: 'pay-${_n++}',
        requestId: requestId,
        method: method,
        amount: q.total,
        receiptNo: receiptNo,
        paidAt: DateTime.now(),
      ),
    );
    _notify();
    return const Ok(null);
  }

  @override
  Future<Result<void>> submitReview(
    String requestId,
    int rating,
    String? comment,
  ) async {
    final r = _req(requestId);
    if (r == null || r.clientId != _uid) {
      return _no('Only the client can review this job.');
    }
    if (r.status != RequestStatus.completed) {
      return _no('You can review a job once it is finished.');
    }
    if (reviews.containsKey(requestId)) {
      return _no('You already rated this job.');
    }
    if (rating < 1 || rating > 5) return _no('Pick 1 to 5 stars.');
    reviews[requestId] = (rating: rating, comment: comment);
    _notify();
    return const Ok(null);
  }

  @override
  Future<Result<int?>> reviewRating(String requestId) async =>
      Ok(reviews[requestId]?.rating);

  // History --------------------------------------------------------------

  @override
  Future<Result<List<JobEntry>>> history({required bool asMechanic}) async {
    final out = <JobEntry>[];
    for (final r in requests.allRequests.reversed) {
      final mine = asMechanic ? r.mechanicId == _uid : r.clientId == _uid;
      final ended =
          r.status == RequestStatus.completed ||
          r.status == RequestStatus.cancelled ||
          r.status == RequestStatus.expired;
      if (!mine || !ended) continue;
      final otherId = asMechanic ? r.clientId : r.mechanicId;
      final q = _liveQuote(r.id);
      final p = _payment(r.id);
      final other = otherId == null ? null : backend.profiles[otherId];
      final mech = requests.mechanics
          .where((m) => m.userId == otherId)
          .firstOrNull;
      final vehicle = backend.vehicles
          .where((v) => v.id == r.vehicleId)
          .firstOrNull;
      out.add(
        JobEntry(
          requestId: r.id,
          kind: r.kind,
          problem: r.problem,
          status: r.status,
          createdAt: r.createdAt,
          completedAt: r.completedAt,
          addressText: r.addressText,
          vehicleLabel: vehicle == null
              ? null
              : '${vehicle.make} ${vehicle.model}',
          regNumber: vehicle?.regNumber,
          otherId: otherId,
          otherName: mech?.fullName ?? other?.fullName,
          otherWorkshop: mech?.workshopName,
          total: q != null && q.isAccepted ? q.total : null,
          paid: p != null,
          paidMethod: p?.method,
          receiptNo: p?.receiptNo,
          paidAt: p?.paidAt,
          rating: reviews[r.id]?.rating,
          comment: reviews[r.id]?.comment,
        ),
      );
    }
    return Ok(out);
  }

  @override
  Future<Result<double>> earningsToday() async {
    var sum = 0.0;
    for (final p in payments) {
      final r = _req(p.requestId);
      if (r?.mechanicId == _uid) sum += p.amount;
    }
    return Ok(sum);
  }
}
