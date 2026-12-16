import 'dart:async';

import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/job_models.dart';
import '../models/request_models.dart';
import '../utils/result.dart';
import 'failure_mapper.dart';
import 'payment_service.dart';
import 'realtime_watch.dart';

/// Everything that happens after a mechanic accepts: job steps, the start
/// code, chat, quotes, payment, reviews, history and earnings. Every rule
/// lives in the database functions (migrations 0007 and 0008); this class only
/// calls them.
abstract interface class JobRepository {
  /// `set_request_status`: the assigned mechanic moves the job one step
  /// (en route, arrived, completed).
  Future<Result<void>> setStatus(String requestId, RequestStatus status);

  /// `verify_start_otp`: the mechanic enters the client's code.
  Future<Result<StartCodeResult>> verifyStartCode(
    String requestId,
    String code,
  );

  /// The client's own start code (`request_start_codes`), or null.
  Future<Result<String?>> startCode(String requestId);

  /// `save_mechanic_position`.
  Future<Result<void>> savePosition(LatLng point);

  // Chat
  Stream<List<ChatMessage>> watchMessages(String requestId);
  Future<Result<void>> sendMessage(String requestId, String body);
  Future<Result<void>> markRead(String requestId);

  // Quotes
  /// The job's live quote (waiting or accepted), else its latest rejected one.
  Stream<Quote?> watchQuote(String requestId);
  Future<Result<void>> proposeQuote(String requestId, List<QuoteItem> items);
  Future<Result<void>> respondQuote(String quoteId, {required bool accept});

  // Payment and review
  Stream<PaymentRecord?> watchPayment(String requestId);

  /// `pay_request` with the receipt number the payment service returned.
  Future<Result<void>> pay(
    String requestId,
    PayMethod method,
    String receiptNo,
  );
  Future<Result<void>> submitReview(
    String requestId,
    int rating,
    String? comment,
  );

  /// The client's rating of a job, or null if not reviewed yet.
  Future<Result<int?>> reviewRating(String requestId);

  // History and earnings
  Future<Result<List<JobEntry>>> history({required bool asMechanic});
  Future<Result<double>> earningsToday();
}

class SupabaseJobRepository implements JobRepository {
  const SupabaseJobRepository(this._client);

  final SupabaseClient _client;

  Future<Result<T>> _guard<T>(
    Future<T> Function() body, {
    required String fallback,
  }) async {
    try {
      return Ok(await body());
    } on Object catch (e) {
      return Err(failureFrom(e, tag: 'job', fallback: fallback));
    }
  }

  @override
  Future<Result<void>> setStatus(String requestId, RequestStatus status) =>
      _guard(
        () => _client.rpc(
          'set_request_status',
          params: {'p_request_id': requestId, 'p_status': status.db},
        ),
        fallback: 'We could not update the job.',
      );

  @override
  Future<Result<StartCodeResult>> verifyStartCode(
    String requestId,
    String code,
  ) => _guard(() async {
    final res = await _client.rpc(
      'verify_start_otp',
      params: {'p_request_id': requestId, 'p_code': code},
    );
    return StartCodeResult.fromJson(Map<String, dynamic>.from(res as Map));
  }, fallback: 'We could not check the code.');

  @override
  Future<Result<String?>> startCode(String requestId) => _guard(() async {
    final row = await _client
        .from('request_start_codes')
        .select('code')
        .eq('request_id', requestId)
        .maybeSingle();
    return row?['code'] as String?;
  }, fallback: 'We could not load your start code.');

  @override
  Future<Result<void>> savePosition(LatLng point) => _guard(
    () => _client.rpc(
      'save_mechanic_position',
      params: {'p_lat': point.latitude, 'p_lng': point.longitude},
    ),
    fallback: 'We could not save your position.',
  );

  @override
  Stream<List<ChatMessage>> watchMessages(String requestId) =>
      watchPostgres<List<ChatMessage>>(
        client: _client,
        tag: 'chat',
        channel: 'messages_$requestId',
        table: 'messages',
        filterColumn: 'request_id',
        filterValue: requestId,
        load: () async {
          final rows = await _client
              .from('messages')
              .select()
              .eq('request_id', requestId)
              .order('sent_at');
          return rows.map(ChatMessage.fromJson).toList();
        },
      );

  @override
  Future<Result<void>> sendMessage(String requestId, String body) => _guard(
    () => _client.rpc(
      'send_message',
      params: {'p_request_id': requestId, 'p_body': body},
    ),
    fallback: 'We could not send your message.',
  );

  @override
  Future<Result<void>> markRead(String requestId) => _guard(
    () =>
        _client.rpc('mark_messages_read', params: {'p_request_id': requestId}),
    fallback: 'We could not mark the messages as read.',
  );

  @override
  Stream<Quote?> watchQuote(String requestId) => watchPostgres<Quote?>(
    client: _client,
    tag: 'quote',
    channel: 'quotes_$requestId',
    table: 'quotes',
    filterColumn: 'request_id',
    filterValue: requestId,
    load: () async {
      final rows = await _client
          .from('quotes')
          .select()
          .eq('request_id', requestId)
          .order('created_at', ascending: false)
          .limit(1);
      return rows.isEmpty ? null : Quote.fromJson(rows.first);
    },
  );

  @override
  Future<Result<void>> proposeQuote(String requestId, List<QuoteItem> items) =>
      _guard(
        () => _client.rpc(
          'propose_quote',
          params: {
            'p_request_id': requestId,
            'p_items': [for (final i in items) i.toJson()],
          },
        ),
        fallback: 'We could not send the quote.',
      );

  @override
  Future<Result<void>> respondQuote(String quoteId, {required bool accept}) =>
      _guard(
        () => _client.rpc(
          'respond_quote',
          params: {'p_quote_id': quoteId, 'p_accept': accept},
        ),
        fallback: 'We could not save your answer.',
      );

  @override
  Stream<PaymentRecord?> watchPayment(String requestId) =>
      watchPostgres<PaymentRecord?>(
        client: _client,
        tag: 'payment',
        channel: 'payments_$requestId',
        table: 'payments',
        filterColumn: 'request_id',
        filterValue: requestId,
        load: () async {
          final row = await _client
              .from('payments')
              .select()
              .eq('request_id', requestId)
              .maybeSingle();
          return row == null ? null : PaymentRecord.fromJson(row);
        },
      );

  @override
  Future<Result<void>> pay(
    String requestId,
    PayMethod method,
    String receiptNo,
  ) => _guard(
    () => _client.rpc(
      'pay_request',
      params: {
        'p_request_id': requestId,
        'p_method': method.db,
        'p_receipt_no': receiptNo,
      },
    ),
    fallback: 'We could not record the payment.',
  );

  @override
  Future<Result<void>> submitReview(
    String requestId,
    int rating,
    String? comment,
  ) => _guard(
    () => _client.rpc(
      'submit_review',
      params: {
        'p_request_id': requestId,
        'p_rating': rating,
        'p_comment': comment,
      },
    ),
    fallback: 'We could not save your review.',
  );

  @override
  Future<Result<int?>> reviewRating(String requestId) => _guard(() async {
    final row = await _client
        .from('reviews')
        .select('rating')
        .eq('request_id', requestId)
        .maybeSingle();
    return (row?['rating'] as num?)?.toInt();
  }, fallback: 'We could not load the review.');

  @override
  Future<Result<List<JobEntry>>> history({required bool asMechanic}) =>
      _guard(() async {
        final rows = await _client.rpc(
          'job_history',
          params: {'p_as': asMechanic ? 'mechanic' : 'client'},
        );
        return [
          for (final r in (rows as List))
            JobEntry.fromJson(Map<String, dynamic>.from(r as Map)),
        ];
      }, fallback: 'We could not load your history.');

  @override
  Future<Result<double>> earningsToday() => _guard(() async {
    final res = await _client.rpc('mechanic_earnings_today');
    return (res as num).toDouble();
  }, fallback: 'We could not load today’s earnings.');
}
