import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../models/job_models.dart';
import '../services/job_providers.dart';
import '../services/mechanic_providers.dart';
import '../services/payment_service.dart';
import '../services/session_providers.dart';
import '../utils/invoice.dart';
import 'glass/glass.dart';

/// "Invoice": builds the PDF for a paid job and opens the system print and
/// save dialog. Shown only when the job is paid and has a quote.
class InvoicePill extends ConsumerStatefulWidget {
  const InvoicePill({
    super.key,
    required this.entry,
    required this.forMechanic,
  });

  final JobEntry entry;

  /// The viewer is the mechanic of the job (otherwise the client).
  final bool forMechanic;

  @override
  ConsumerState<InvoicePill> createState() => _InvoicePillState();
}

class _InvoicePillState extends ConsumerState<InvoicePill> {
  bool _busy = false;

  Future<void> _open() async {
    final e = widget.entry;
    setState(() => _busy = true);
    try {
      final quote = await ref.read(quoteProvider(e.requestId).future);
      if (quote == null || !quote.isAccepted) {
        throw StateError('no accepted quote');
      }
      final me = ref.read(profileProvider).value?.fullName ?? '';
      final workshop = widget.forMechanic
          ? ref.read(mechanicProvider).value?.workshopName
          : e.otherWorkshop;
      final data = InvoiceData(
        receiptNo: e.receiptNo ?? '',
        issuedAt: e.paidAt ?? e.completedAt ?? DateTime.now(),
        clientName: widget.forMechanic ? (e.otherName ?? 'Client') : me,
        providerName: widget.forMechanic ? me : (e.otherName ?? 'Mechanic'),
        workshop: workshop,
        problem: e.problem.label,
        vehicle: e.vehicleLabel,
        regNumber: e.regNumber,
        address: e.addressText,
        items: quote.items,
        method: e.paidMethod ?? PayMethod.cash,
      );
      final regular = pw.Font.ttf(
        await rootBundle.load('assets/fonts/PlusJakartaSans-Regular.ttf'),
      );
      final bold = pw.Font.ttf(
        await rootBundle.load('assets/fonts/PlusJakartaSans-Bold.ttf'),
      );
      final bytes = await buildInvoicePdf(data, regular: regular, bold: bold);
      await Printing.layoutPdf(
        name: 'ATG-invoice-${data.receiptNo}.pdf',
        onLayout: (_) async => bytes,
      );
    } on Object {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('We could not make the invoice.')),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.entry;
    if (!e.paid || e.receiptNo == null) return const SizedBox.shrink();
    return GlassPill(
      label: _busy ? 'Making invoice…' : 'Invoice (PDF)',
      icon: Icons.picture_as_pdf_rounded,
      onTap: _busy ? null : _open,
    );
  }
}
