import 'package:latlong2/latlong.dart';

import '../services/payment_service.dart' show PayMethod;
import 'request_models.dart';

/// One chat message (`messages`).
class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.requestId,
    required this.senderId,
    required this.body,
    required this.sentAt,
    this.readAt,
  });

  final String id;
  final String requestId;
  final String senderId;
  final String body;
  final DateTime sentAt;

  /// When the other party read it; null while unread (one tick, then two).
  final DateTime? readAt;

  bool get isRead => readAt != null;

  factory ChatMessage.fromJson(Map<String, dynamic> json) => ChatMessage(
    id: json['id'] as String,
    requestId: json['request_id'] as String,
    senderId: json['sender_id'] as String,
    body: (json['body'] as String?) ?? '',
    sentAt:
        DateTime.tryParse('${json['sent_at']}')?.toLocal() ?? DateTime.now(),
    readAt: DateTime.tryParse('${json['read_at']}')?.toLocal(),
  );
}

/// Messages from the other party that this user has not read yet.
int unreadFrom(List<ChatMessage> messages, String me) =>
    messages.where((m) => m.senderId != me && !m.isRead).length;

/// Mirrors the `quote_status_t` Postgres enum.
enum QuoteStatus {
  proposed('proposed'),
  accepted('accepted'),
  rejected('rejected');

  const QuoteStatus(this.db);

  final String db;

  static QuoteStatus? tryParse(Object? raw) {
    for (final s in QuoteStatus.values) {
      if (s.db == raw) return s;
    }
    return null;
  }
}

/// One line of a quote. [price] is per unit, in rupees.
class QuoteItem {
  const QuoteItem({
    required this.label,
    required this.qty,
    required this.price,
  });

  final String label;
  final int qty;
  final double price;

  double get lineTotal => qty * price;

  Map<String, dynamic> toJson() => {'label': label, 'qty': qty, 'price': price};

  factory QuoteItem.fromJson(Map<String, dynamic> json) => QuoteItem(
    label: (json['label'] as String?) ?? '',
    qty: (json['qty'] as num?)?.toInt() ?? 1,
    price: (json['price'] as num?)?.toDouble() ?? 0,
  );
}

/// What the quote screen shows while it is being built. The server recomputes
/// the same total; this is only for display.
double quoteTotal(Iterable<QuoteItem> items) =>
    items.fold(0.0, (sum, i) => sum + i.lineTotal);

/// A quote (`quotes`).
class Quote {
  const Quote({
    required this.id,
    required this.requestId,
    required this.items,
    required this.total,
    required this.status,
    this.createdAt,
  });

  final String id;
  final String requestId;
  final List<QuoteItem> items;
  final double total;
  final QuoteStatus status;
  final DateTime? createdAt;

  bool get isProposed => status == QuoteStatus.proposed;
  bool get isAccepted => status == QuoteStatus.accepted;

  factory Quote.fromJson(Map<String, dynamic> json) => Quote(
    id: json['id'] as String,
    requestId: json['request_id'] as String,
    items: [
      for (final i in (json['items'] as List? ?? const []))
        if (i is Map) QuoteItem.fromJson(Map<String, dynamic>.from(i)),
    ],
    total: (json['total'] as num).toDouble(),
    status: QuoteStatus.tryParse(json['status']) ?? QuoteStatus.proposed,
    createdAt: DateTime.tryParse('${json['created_at']}')?.toLocal(),
  );
}

/// A payment (`payments`).
class PaymentRecord {
  const PaymentRecord({
    required this.id,
    required this.requestId,
    required this.method,
    required this.amount,
    required this.receiptNo,
    required this.paidAt,
  });

  final String id;
  final String requestId;
  final PayMethod method;
  final double amount;
  final String receiptNo;
  final DateTime paidAt;

  factory PaymentRecord.fromJson(Map<String, dynamic> json) => PaymentRecord(
    id: json['id'] as String,
    requestId: json['request_id'] as String,
    method: PayMethod.tryParse(json['method']) ?? PayMethod.cash,
    amount: (json['amount'] as num).toDouble(),
    receiptNo: (json['receipt_no'] as String?) ?? '',
    paidAt:
        DateTime.tryParse('${json['paid_at']}')?.toLocal() ?? DateTime.now(),
  );
}

/// What `verify_start_otp` answers. A wrong code is an answer, not an error.
class StartCodeResult {
  const StartCodeResult({
    required this.ok,
    this.attemptsLeft = 0,
    this.lockedSeconds,
  });

  final bool ok;
  final int attemptsLeft;

  /// Set when the job is locked after too many wrong codes.
  final int? lockedSeconds;

  bool get isLocked => lockedSeconds != null;

  factory StartCodeResult.fromJson(Map<String, dynamic> json) =>
      StartCodeResult(
        ok: json['ok'] == true,
        attemptsLeft: (json['attempts_left'] as num?)?.toInt() ?? 0,
        lockedSeconds: (json['locked_seconds'] as num?)?.toInt(),
      );
}

/// One finished job as `job_history` lists it, for either side.
class JobEntry {
  const JobEntry({
    required this.requestId,
    required this.kind,
    required this.problem,
    required this.status,
    this.createdAt,
    this.completedAt,
    this.addressText,
    this.vehicleLabel,
    this.regNumber,
    this.otherId,
    this.otherName,
    this.otherWorkshop,
    this.estMin,
    this.estMax,
    this.total,
    this.paid = false,
    this.paidMethod,
    this.receiptNo,
    this.paidAt,
    this.rating,
    this.comment,
  });

  final String requestId;
  final RequestKind kind;
  final Problem problem;
  final RequestStatus status;
  final DateTime? createdAt;
  final DateTime? completedAt;
  final String? addressText;
  final String? vehicleLabel;
  final String? regNumber;

  /// The mechanic (client side) or the client (mechanic side).
  final String? otherId;
  final String? otherName;
  final String? otherWorkshop;
  final int? estMin;
  final int? estMax;

  /// The accepted quote's total, or null when the job had no quote.
  final double? total;
  final bool paid;
  final PayMethod? paidMethod;
  final String? receiptNo;
  final DateTime? paidAt;
  final int? rating;
  final String? comment;

  bool get isCompleted => status == RequestStatus.completed;

  /// Completed with a bill that is not paid yet.
  bool get needsPayment => isCompleted && (total ?? 0) > 0 && !paid;

  DateTime? get when => completedAt ?? createdAt;

  factory JobEntry.fromJson(Map<String, dynamic> json) => JobEntry(
    requestId: json['request_id'] as String,
    kind: RequestKind.tryParse(json['kind']) ?? RequestKind.sos,
    problem: Problem.tryParse(json['problem']) ?? Problem.other,
    status: RequestStatus.tryParse(json['status']) ?? RequestStatus.completed,
    createdAt: DateTime.tryParse('${json['created_at']}')?.toLocal(),
    completedAt: DateTime.tryParse('${json['completed_at']}')?.toLocal(),
    addressText: json['address_text'] as String?,
    vehicleLabel: json['vehicle_label'] as String?,
    regNumber: json['reg_number'] as String?,
    otherId: json['other_id'] as String?,
    otherName: json['other_name'] as String?,
    otherWorkshop: json['other_workshop'] as String?,
    estMin: (json['est_min'] as num?)?.toInt(),
    estMax: (json['est_max'] as num?)?.toInt(),
    total: (json['total'] as num?)?.toDouble(),
    paid: json['paid'] == true,
    paidMethod: PayMethod.tryParse(json['paid_method']),
    receiptNo: json['receipt_no'] as String?,
    paidAt: DateTime.tryParse('${json['paid_at']}')?.toLocal(),
    rating: (json['rating'] as num?)?.toInt(),
    comment: json['comment'] as String?,
  );
}

/// A live position on `loc:{request_id}`. The mechanic's carries the route
/// progress too, so the client's ETA falls as the marker moves.
class LocationFix {
  const LocationFix({
    required this.role,
    required this.point,
    required this.at,
    this.speedKmh = 0,
    this.etaMin,
    this.leftKm,
  });

  /// `mechanic` or `client`.
  final String role;
  final LatLng point;
  final DateTime at;
  final double speedKmh;

  /// Minutes still to travel, in real time (time warp included).
  final double? etaMin;
  final double? leftKm;

  Map<String, dynamic> toPayload() => {
    'role': role,
    'lat': point.latitude,
    'lng': point.longitude,
    'speed': speedKmh,
    'ts': at.toUtc().millisecondsSinceEpoch,
    if (etaMin != null) 'eta_min': etaMin,
    if (leftKm != null) 'left_km': leftKm,
  };

  /// Reads a broadcast payload; null when it is not a usable position.
  static LocationFix? tryParse(Map<String, dynamic> json) {
    final lat = json['lat'];
    final lng = json['lng'];
    final role = json['role'];
    if (lat is! num || lng is! num || role is! String) return null;
    if (lat < -90 || lat > 90 || lng < -180 || lng > 180) return null;
    final ts = json['ts'];
    return LocationFix(
      role: role,
      point: LatLng(lat.toDouble(), lng.toDouble()),
      at: ts is num
          ? DateTime.fromMillisecondsSinceEpoch(ts.toInt(), isUtc: true)
          : DateTime.now().toUtc(),
      speedKmh: (json['speed'] as num?)?.toDouble() ?? 0,
      etaMin: (json['eta_min'] as num?)?.toDouble(),
      leftKm: (json['left_km'] as num?)?.toDouble(),
    );
  }
}
