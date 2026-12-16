import 'package:atg/core/models/job_models.dart';
import 'package:atg/core/models/request_models.dart';
import 'package:atg/features/mechanic/domain/quote_draft.dart';
import 'package:flutter_test/flutter_test.dart';

QuoteItem line({String label = 'Labour', int qty = 1, double price = 100}) =>
    QuoteItem(label: label, qty: qty, price: price);

void main() {
  group('parseQuotePrice', () {
    test('reads plain, comma and rupee-sign amounts', () {
      expect(parseQuotePrice('250'), 250);
      expect(parseQuotePrice(' 1,250 '), 1250);
      expect(parseQuotePrice('₹99.5'), 99.5);
    });

    test('rounds to paise', () {
      expect(parseQuotePrice('10.005'), 10.01);
    });

    test('refuses empty and non-numbers', () {
      expect(parseQuotePrice(''), isNull);
      expect(parseQuotePrice('abc'), isNull);
      expect(parseQuotePrice('1.2.3'), isNull);
      expect(parseQuotePrice('NaN'), isNull);
      expect(parseQuotePrice('Infinity'), isNull);
    });
  });

  group('validateQuoteItems', () {
    test('accepts a normal quote', () {
      expect(
        validateQuoteItems([line(), line(label: 'Parts', qty: 2)]),
        isNull,
      );
    });

    test('needs a line, a name, a price and a sane quantity', () {
      expect(validateQuoteItems(const []), 'Add at least one line.');
      expect(validateQuoteItems([line(label: '  ')]), 'Line 1 needs a name.');
      expect(
        validateQuoteItems([line(price: 0)]),
        'Line 1 needs a price above zero.',
      );
      expect(
        validateQuoteItems([line(), line(qty: 0)]),
        'Line 2: the quantity is 1 to 99.',
      );
      expect(
        validateQuoteItems([line(qty: 100)]),
        'Line 1: the quantity is 1 to 99.',
      );
    });

    test('mirrors the server limits', () {
      expect(
        validateQuoteItems([line(label: 'x' * 61)]),
        'Line 1: keep the name under 60 characters.',
      );
      expect(
        validateQuoteItems([line(price: 100001)]),
        'Line 1: the price is too high.',
      );
      expect(
        validateQuoteItems([for (var i = 0; i < 11; i++) line()]),
        'A quote can have up to 10 lines.',
      );
      expect(
        validateQuoteItems([line(price: 100000, qty: 2), line(price: 100)]),
        'The total is too high for one quote.',
      );
    });
  });

  group('presetsFor', () {
    test('every problem has a usable first line', () {
      for (final p in Problem.values) {
        final presets = presetsFor(p);
        expect(presets, isNotEmpty);
        expect(validateQuoteItems([presets.first]), isNull);
      }
    });

    test('a flat tyre starts with the visiting charge', () {
      expect(presetsFor(Problem.flatTyre).first.label, 'Visiting charge');
    });
  });
}
