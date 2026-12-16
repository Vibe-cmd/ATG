import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/job_models.dart';
import '../../../core/services/job_providers.dart';
import '../../../core/services/payment_service.dart';
import '../../../core/services/providers.dart';
import '../../../core/theme/atg_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/utils/invoice.dart';
import '../../../core/widgets/glass/glass.dart';
import '../../../core/widgets/invoice_pill.dart';
import '../../../core/widgets/quote_lines.dart';
import '../../../core/widgets/review_sheet.dart';
import '../../auth/widgets/auth_scaffold.dart' show ErrorCard;

/// `/request/:id/pay`: the simulated payment. The client picks UPI, card or
/// cash, a fake processing step runs behind `PaymentService`, and the receipt
/// number it returns is recorded by `pay_request`. No money moves.
class PaymentScreen extends ConsumerStatefulWidget {
  const PaymentScreen({super.key, required this.requestId});

  final String requestId;

  @override
  ConsumerState<PaymentScreen> createState() => _PaymentScreenState();
}

class _PaymentScreenState extends ConsumerState<PaymentScreen> {
  PayMethod _method = PayMethod.upi;
  bool _processing = false;
  String? _error;

  Future<void> _pay(Quote quote) async {
    setState(() {
      _processing = true;
      _error = null;
    });
    try {
      final receipt = await ref
          .read(paymentServiceProvider)
          .pay(amount: quote.total, method: _method);
      final result = await ref
          .read(jobRepositoryProvider)
          .pay(widget.requestId, _method, receipt.receiptNo);
      if (!mounted) return;
      final failure = result.failureOrNull;
      if (failure == null) {
        ref.invalidate(historyProvider);
        ref.invalidate(jobEntryProvider);
        ref.invalidate(payableJobProvider);
      }
      setState(() {
        _processing = false;
        _error = failure?.message;
      });
    } on Object {
      if (!mounted) return;
      setState(() {
        _processing = false;
        _error = 'The payment could not be completed. You were not charged.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final id = widget.requestId;
    final quote = ref.watch(quoteProvider(id));
    final payment = ref.watch(paymentProvider(id));

    Widget body;
    if (quote.isLoading || payment.isLoading) {
      body = const Padding(
        padding: EdgeInsets.symmetric(vertical: 80),
        child: Center(child: CircularProgressIndicator(color: AtgColors.azure)),
      );
    } else if (quote.hasError || payment.hasError) {
      body = ErrorCard(
        message: 'We could not load the bill.',
        onRetry: () {
          ref.invalidate(quoteProvider(id));
          ref.invalidate(paymentProvider(id));
        },
      );
    } else if (payment.value != null) {
      body = _Receipt(requestId: id, payment: payment.value!);
    } else if (quote.value == null || !quote.value!.isAccepted) {
      body = GlassCard(
        child: Text(
          'There is nothing to pay for this job.',
          style: AtgText.body(size: 14),
        ),
      );
    } else {
      body = _Checkout(
        quote: quote.value!,
        method: _method,
        processing: _processing,
        error: _error,
        onMethod: (m) => setState(() => _method = m),
        onPay: () => _pay(quote.value!),
      );
    }

    return Scaffold(
      body: OrbBackground(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
            children: [
              Row(
                children: [
                  GlassPill(
                    label: 'Back',
                    icon: Icons.arrow_back_rounded,
                    onTap: _processing
                        ? null
                        : () => context.canPop()
                              ? context.pop()
                              : context.go('/request/$id'),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              body,
            ],
          ),
        ),
      ),
    );
  }
}

class _Checkout extends StatelessWidget {
  const _Checkout({
    required this.quote,
    required this.method,
    required this.processing,
    required this.error,
    required this.onMethod,
    required this.onPay,
  });

  final Quote quote;
  final PayMethod method;
  final bool processing;
  final String? error;
  final ValueChanged<PayMethod> onMethod;
  final VoidCallback onPay;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Pay for the job', style: AtgText.headline(30)),
        const SizedBox(height: 14),
        GlassCard(
          radius: AtgRadii.cardLg,
          child: QuoteLines(items: quote.items, total: quote.total),
        ),
        const SizedBox(height: 18),
        Text('PAY WITH', style: AtgText.label()),
        const SizedBox(height: 8),
        for (final m in PayMethod.values) ...[
          _MethodTile(
            method: m,
            selected: m == method,
            onTap: processing ? null : () => onMethod(m),
          ),
          const SizedBox(height: 8),
        ],
        const SizedBox(height: 6),
        if (processing)
          const GlassCard(
            child: Row(
              children: [
                SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    color: AtgColors.azure,
                  ),
                ),
                SizedBox(width: 14),
                Expanded(child: Text('Processing your payment…')),
              ],
            ),
          )
        else
          PrimaryCta(
            label: method == PayMethod.cash
                ? 'Confirm ${rupeeText(quote.total)} paid in cash'
                : 'Pay ${rupeeText(quote.total)}',
            icon: Icons.lock_rounded,
            onPressed: onPay,
          ),
        if (error != null) ...[
          const SizedBox(height: 12),
          ErrorCard(message: error!),
        ],
        const SizedBox(height: 12),
        Text(
          'Demo payment: no real money moves.',
          textAlign: TextAlign.center,
          style: AtgText.caption(size: 12),
        ),
      ],
    );
  }
}

class _MethodTile extends StatelessWidget {
  const _MethodTile({
    required this.method,
    required this.selected,
    required this.onTap,
  });

  final PayMethod method;
  final bool selected;
  final VoidCallback? onTap;

  (IconData, String, String) get _info => switch (method) {
    PayMethod.upi => (
      Icons.qr_code_2_rounded,
      'UPI',
      'Pay from any UPI app (simulated)',
    ),
    PayMethod.card => (
      Icons.credit_card_rounded,
      'Card',
      'Card ending 4242 (simulated)',
    ),
    PayMethod.cash => (
      Icons.payments_rounded,
      'Cash',
      'Pay your mechanic in person',
    ),
  };

  @override
  Widget build(BuildContext context) {
    final (icon, title, caption) = _info;
    return Semantics(
      button: true,
      selected: selected,
      label: '$title. $caption',
      excludeSemantics: true,
      child: GlassCard(
        key: ValueKey('method-${method.db}'),
        onTap: onTap,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Icon(icon, color: selected ? AtgColors.azure : AtgColors.mute),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: AtgText.title(size: 16)),
                  Text(caption, style: AtgText.caption(size: 12.5)),
                ],
              ),
            ),
            Icon(
              selected
                  ? Icons.radio_button_checked_rounded
                  : Icons.radio_button_unchecked_rounded,
              color: selected ? AtgColors.azure : AtgColors.mute,
            ),
          ],
        ),
      ),
    );
  }
}

class _Receipt extends ConsumerWidget {
  const _Receipt({required this.requestId, required this.payment});

  final String requestId;
  final PaymentRecord payment;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entry = ref
        .watch(jobEntryProvider((id: requestId, asMechanic: false)))
        .value;
    final rating = ref.watch(reviewRatingProvider(requestId)).value;
    final name = entry?.otherName ?? 'your mechanic';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 10),
        const Center(
          child: Icon(
            Icons.check_circle_rounded,
            color: AtgColors.ok,
            size: 72,
          ),
        ),
        const SizedBox(height: 10),
        Text(
          'Payment received',
          textAlign: TextAlign.center,
          style: AtgText.headline(30),
        ),
        const SizedBox(height: 14),
        GlassCard(
          radius: AtgRadii.cardLg,
          child: Column(
            children: [
              Text(
                rupeeText(payment.amount),
                key: const ValueKey('receipt-amount'),
                style: AtgText.headline(34, color: AtgColors.azure),
              ),
              const SizedBox(height: 10),
              _Row('Method', payment.method.label),
              _Row('Receipt no.', payment.receiptNo),
              _Row('Paid on', _stamp(payment.paidAt)),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            if (entry != null) InvoicePill(entry: entry, forMechanic: false),
            if (rating == null)
              GlassPill(
                label: 'Rate $name',
                icon: Icons.star_rounded,
                iconColor: AtgColors.warn,
                onTap: () => showReviewSheet(
                  context,
                  requestId: requestId,
                  mechanicName: name,
                ),
              ),
          ],
        ),
        const SizedBox(height: 18),
        PrimaryCta(
          label: 'Done',
          icon: Icons.home_rounded,
          onPressed: () => context.go('/'),
        ),
      ],
    );
  }

  static String _stamp(DateTime d) {
    String two(int n) => n.toString().padLeft(2, '0');
    final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
    return '${two(d.day)}/${two(d.month)}/${d.year}, $h:${two(d.minute)} '
        '${d.hour < 12 ? 'am' : 'pm'}';
  }
}

class _Row extends StatelessWidget {
  const _Row(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      children: [
        Text(label, style: AtgText.caption(size: 13)),
        const Spacer(),
        Flexible(
          child: Text(
            value,
            style: AtgText.body(size: 14),
            textAlign: TextAlign.end,
          ),
        ),
      ],
    ),
  );
}
