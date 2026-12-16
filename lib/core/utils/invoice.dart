import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../models/job_models.dart';
import '../services/payment_service.dart';

/// Everything an invoice shows. Built from a history entry, its accepted quote
/// and its payment, so the PDF total is always the quote total.
class InvoiceData {
  const InvoiceData({
    required this.receiptNo,
    required this.issuedAt,
    required this.clientName,
    required this.providerName,
    required this.problem,
    required this.items,
    required this.method,
    this.workshop,
    this.vehicle,
    this.regNumber,
    this.address,
  });

  final String receiptNo;
  final DateTime issuedAt;
  final String clientName;
  final String providerName;
  final String? workshop;
  final String problem;
  final String? vehicle;
  final String? regNumber;
  final String? address;
  final List<QuoteItem> items;
  final PayMethod method;

  double get total => quoteTotal(items);
}

/// "Rs 1,250.50". The PDF uses "Rs" because the rupee sign is missing from
/// the standard PDF fonts.
String rupees(num amount) {
  final fixed = amount.toStringAsFixed(2);
  final parts = fixed.split('.');
  final whole = parts[0];
  final buf = StringBuffer();
  for (var i = 0; i < whole.length; i++) {
    if (i > 0 && (whole.length - i) % 3 == 0) buf.write(',');
    buf.write(whole[i]);
  }
  final frac = parts[1] == '00' ? '' : '.${parts[1]}';
  return 'Rs $buf$frac';
}

/// "₹1,250.50" for the screens.
String rupeeText(num amount) => rupees(amount).replaceFirst('Rs ', '₹');

/// Builds a one-page A4 invoice. Pass bundled fonts for full Unicode; without
/// them the built-in Helvetica is used (enough for Latin text).
Future<Uint8List> buildInvoicePdf(
  InvoiceData data, {
  pw.Font? regular,
  pw.Font? bold,
  bool compress = true,
}) async {
  final doc = pw.Document(
    compress: compress,
    title: 'ATG invoice ${data.receiptNo}',
    author: 'ATG - Anytime Garage',
    theme: regular == null || bold == null
        ? null
        : pw.ThemeData.withFont(base: regular, bold: bold),
  );
  const ink = PdfColor.fromInt(0xFF1F2F4A);
  const mute = PdfColor.fromInt(0xFF6B7E99);
  const azure = PdfColor.fromInt(0xFF1B84FC);

  String date(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

  pw.Widget cell(String text, {bool strong = false, pw.TextAlign? align}) =>
      pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 5, horizontal: 6),
        child: pw.Text(
          text,
          textAlign: align,
          style: pw.TextStyle(
            fontSize: 11,
            color: ink,
            fontWeight: strong ? pw.FontWeight.bold : pw.FontWeight.normal,
          ),
        ),
      );

  doc.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(40),
      build: (context) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    'ATG',
                    style: pw.TextStyle(
                      fontSize: 28,
                      fontWeight: pw.FontWeight.bold,
                      color: azure,
                    ),
                  ),
                  pw.Text(
                    'Anytime Garage',
                    style: const pw.TextStyle(fontSize: 11, color: mute),
                  ),
                ],
              ),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Text(
                    'INVOICE',
                    style: pw.TextStyle(
                      fontSize: 18,
                      fontWeight: pw.FontWeight.bold,
                      color: ink,
                    ),
                  ),
                  pw.Text(
                    data.receiptNo,
                    style: const pw.TextStyle(fontSize: 11, color: ink),
                  ),
                  pw.Text(
                    date(data.issuedAt),
                    style: const pw.TextStyle(fontSize: 11, color: mute),
                  ),
                ],
              ),
            ],
          ),
          pw.SizedBox(height: 22),
          pw.Divider(color: PdfColors.grey400),
          pw.SizedBox(height: 10),
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      'BILLED TO',
                      style: const pw.TextStyle(fontSize: 9, color: mute),
                    ),
                    pw.Text(
                      data.clientName,
                      style: pw.TextStyle(
                        fontSize: 13,
                        fontWeight: pw.FontWeight.bold,
                        color: ink,
                      ),
                    ),
                    if ((data.vehicle ?? '').isNotEmpty)
                      pw.Text(
                        '${data.vehicle}'
                        '${(data.regNumber ?? '').isEmpty ? '' : '  ${data.regNumber}'}',
                        style: const pw.TextStyle(fontSize: 11, color: ink),
                      ),
                    if ((data.address ?? '').isNotEmpty)
                      pw.Text(
                        data.address!,
                        style: const pw.TextStyle(fontSize: 11, color: mute),
                      ),
                  ],
                ),
              ),
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      'SERVICE BY',
                      style: const pw.TextStyle(fontSize: 9, color: mute),
                    ),
                    pw.Text(
                      data.providerName,
                      style: pw.TextStyle(
                        fontSize: 13,
                        fontWeight: pw.FontWeight.bold,
                        color: ink,
                      ),
                    ),
                    if ((data.workshop ?? '').isNotEmpty)
                      pw.Text(
                        data.workshop!,
                        style: const pw.TextStyle(fontSize: 11, color: ink),
                      ),
                    pw.Text(
                      'Job: ${data.problem}',
                      style: const pw.TextStyle(fontSize: 11, color: mute),
                    ),
                  ],
                ),
              ),
            ],
          ),
          pw.SizedBox(height: 22),
          pw.Table(
            border: const pw.TableBorder(
              horizontalInside: pw.BorderSide(color: PdfColors.grey300),
              bottom: pw.BorderSide(color: PdfColors.grey400),
              top: pw.BorderSide(color: PdfColors.grey400),
            ),
            columnWidths: {
              0: const pw.FlexColumnWidth(5),
              1: const pw.FlexColumnWidth(1),
              2: const pw.FlexColumnWidth(2),
              3: const pw.FlexColumnWidth(2),
            },
            children: [
              pw.TableRow(
                children: [
                  cell('Item', strong: true),
                  cell('Qty', strong: true, align: pw.TextAlign.right),
                  cell('Price', strong: true, align: pw.TextAlign.right),
                  cell('Amount', strong: true, align: pw.TextAlign.right),
                ],
              ),
              for (final i in data.items)
                pw.TableRow(
                  children: [
                    cell(i.label),
                    cell('${i.qty}', align: pw.TextAlign.right),
                    cell(rupees(i.price), align: pw.TextAlign.right),
                    cell(rupees(i.lineTotal), align: pw.TextAlign.right),
                  ],
                ),
            ],
          ),
          pw.SizedBox(height: 12),
          pw.Align(
            alignment: pw.Alignment.centerRight,
            child: pw.Text(
              'Total  ${rupees(data.total)}',
              style: pw.TextStyle(
                fontSize: 16,
                fontWeight: pw.FontWeight.bold,
                color: azure,
              ),
            ),
          ),
          pw.SizedBox(height: 4),
          pw.Align(
            alignment: pw.Alignment.centerRight,
            child: pw.Text(
              'Paid by ${data.method.label} - receipt ${data.receiptNo}',
              style: const pw.TextStyle(fontSize: 10, color: mute),
            ),
          ),
          pw.Spacer(),
          pw.Divider(color: PdfColors.grey400),
          pw.Text(
            'This is a demonstration invoice from the ATG college project. '
            'The payment was simulated and no money moved.',
            style: const pw.TextStyle(fontSize: 9, color: mute),
          ),
        ],
      ),
    ),
  );
  return doc.save();
}
