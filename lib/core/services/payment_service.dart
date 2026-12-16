import 'dart:math';

/// Mirrors the `pay_method_t` Postgres enum.
enum PayMethod {
  upi('upi', 'UPI'),
  card('card', 'Card'),
  cash('cash', 'Cash');

  const PayMethod(this.db, this.label);

  final String db;
  final String label;

  static PayMethod? tryParse(Object? raw) {
    for (final m in PayMethod.values) {
      if (m.db == raw) return m;
    }
    return null;
  }
}

class PaymentReceipt {
  const PaymentReceipt({
    required this.receiptNo,
    required this.amount,
    required this.method,
    required this.paidAt,
  });

  final String receiptNo;
  final double amount;
  final PayMethod method;
  final DateTime paidAt;
}

/// Takes a payment. Simulated in the demo; the real gateway is out of scope.
abstract interface class PaymentService {
  Future<PaymentReceipt> pay({
    required double amount,
    required PayMethod method,
  });
}

/// Fake processing delay and a receipt number (`ATG-YYMMDD-NNNN`, the format
/// the database accepts). The amount is only displayed: the server takes the
/// amount from the accepted quote.
class SimulatedPaymentService implements PaymentService {
  SimulatedPaymentService({
    this.processingDelay = const Duration(milliseconds: 1500),
    Random? random,
    DateTime Function()? clock,
  }) : _random = random ?? Random(),
       _clock = clock ?? DateTime.now;

  final Duration processingDelay;
  final Random _random;
  final DateTime Function() _clock;

  @override
  Future<PaymentReceipt> pay({
    required double amount,
    required PayMethod method,
  }) async {
    await Future<void>.delayed(processingDelay);
    final now = _clock();
    String two(int n) => n.toString().padLeft(2, '0');
    final receipt =
        'ATG-${now.year % 100}${two(now.month)}${two(now.day)}-'
        '${1000 + _random.nextInt(9000)}';
    return PaymentReceipt(
      receiptNo: receipt,
      amount: amount,
      method: method,
      paidAt: now,
    );
  }
}

class LivePaymentService implements PaymentService {
  @override
  Future<PaymentReceipt> pay({
    required double amount,
    required PayMethod method,
  }) => throw UnimplementedError('A real payment gateway is not built.');
}
