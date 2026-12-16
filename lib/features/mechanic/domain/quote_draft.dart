import '../../../core/models/job_models.dart';
import '../../../core/models/request_models.dart';

/// Limits that mirror `propose_quote` in migration 0008. The server checks
/// them again; these only give an answer before the call.
const maxQuoteLines = 10;
const maxQuoteQty = 99;
const maxQuotePrice = 100000.0;
const maxQuoteTotal = 200000.0;
const maxLabelLength = 60;

/// Reads a price typed by a person ("1,250", "250.5", " 99 ") into rupees, or
/// null if it is not a usable amount.
double? parseQuotePrice(String raw) {
  final cleaned = raw.replaceAll(',', '').replaceAll('₹', '').trim();
  if (cleaned.isEmpty) return null;
  final value = double.tryParse(cleaned);
  if (value == null || value.isNaN || value.isInfinite) return null;
  return (value * 100).round() / 100;
}

/// Why a quote cannot be sent yet, in plain words, or null when it is fine.
String? validateQuoteItems(List<QuoteItem> items) {
  if (items.isEmpty) return 'Add at least one line.';
  if (items.length > maxQuoteLines) {
    return 'A quote can have up to $maxQuoteLines lines.';
  }
  for (final (i, item) in items.indexed) {
    final n = i + 1;
    final label = item.label.trim();
    if (label.isEmpty) return 'Line $n needs a name.';
    if (label.length > maxLabelLength) {
      return 'Line $n: keep the name under $maxLabelLength characters.';
    }
    if (item.qty < 1 || item.qty > maxQuoteQty) {
      return 'Line $n: the quantity is 1 to $maxQuoteQty.';
    }
    if (item.price <= 0) return 'Line $n needs a price above zero.';
    if (item.price > maxQuotePrice) {
      return 'Line $n: the price is too high.';
    }
  }
  if (quoteTotal(items) > maxQuoteTotal) {
    return 'The total is too high for one quote.';
  }
  return null;
}

/// Starting lines a mechanic can add with one tap. Demo prices; the mechanic
/// edits them.
const quotePresets = <Problem, List<QuoteItem>>{
  Problem.flatTyre: [
    QuoteItem(label: 'Visiting charge', qty: 1, price: 150),
    QuoteItem(label: 'Puncture repair', qty: 1, price: 200),
    QuoteItem(label: 'Tube replacement', qty: 1, price: 350),
  ],
  Problem.deadBattery: [
    QuoteItem(label: 'Visiting charge', qty: 1, price: 150),
    QuoteItem(label: 'Jump start', qty: 1, price: 250),
    QuoteItem(label: 'Battery replacement', qty: 1, price: 3200),
  ],
  Problem.wontStart: [
    QuoteItem(label: 'Visiting charge', qty: 1, price: 150),
    QuoteItem(label: 'Diagnosis', qty: 1, price: 300),
    QuoteItem(label: 'Spark plugs', qty: 1, price: 450),
  ],
  Problem.engineTrouble: [
    QuoteItem(label: 'Visiting charge', qty: 1, price: 150),
    QuoteItem(label: 'Diagnosis', qty: 1, price: 500),
    QuoteItem(label: 'Labour', qty: 1, price: 800),
  ],
  Problem.outOfFuel: [
    QuoteItem(label: 'Visiting charge', qty: 1, price: 150),
    QuoteItem(label: 'Fuel (can)', qty: 1, price: 300),
  ],
  Problem.towing: [
    QuoteItem(label: 'Towing (first 5 km)', qty: 1, price: 1200),
    QuoteItem(label: 'Extra distance (per km)', qty: 1, price: 60),
  ],
};

/// The default lines for a problem; "Visiting charge" for anything else.
List<QuoteItem> presetsFor(Problem problem) =>
    quotePresets[problem] ??
    const [
      QuoteItem(label: 'Visiting charge', qty: 1, price: 150),
      QuoteItem(label: 'Labour', qty: 1, price: 300),
    ];
