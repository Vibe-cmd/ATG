import 'package:atg/core/utils/validators.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Validators.fullName', () {
    test('rejects empty and one letter names', () {
      expect(Validators.fullName(null), isNotNull);
      expect(Validators.fullName('   '), isNotNull);
      expect(Validators.fullName('A'), isNotNull);
    });
    test(
      'accepts a normal name',
      () => expect(Validators.fullName('Aarav Shah'), isNull),
    );
  });

  group('Validators.email', () {
    test('rejects blanks and malformed addresses', () {
      for (final bad in ['', 'aarav', 'aarav@', '@x.com', 'a b@x.com', 'a@x']) {
        expect(Validators.email(bad), isNotNull, reason: bad);
      }
    });
    test('accepts valid addresses, trimming spaces', () {
      expect(Validators.email('aarav@example.com'), isNull);
      expect(Validators.email('  aarav.s+atg@mail.co.in '), isNull);
    });
  });

  group('Validators.password', () {
    test('needs at least 8 characters', () {
      expect(Validators.password(''), isNotNull);
      expect(Validators.password('1234567'), isNotNull);
      expect(Validators.password('12345678'), isNull);
    });
  });

  group('Validators.phone', () {
    test('accepts Indian mobiles in common formats', () {
      for (final ok in [
        '9876543210',
        '98765 43210',
        '+91 98765-43210',
        '919876543210',
        '09876543210',
      ]) {
        expect(Validators.phone(ok), isNull, reason: ok);
        expect(Validators.normalisePhone(ok), '+919876543210', reason: ok);
      }
    });
    test('rejects short, long and non-mobile numbers', () {
      for (final bad in [
        '',
        '12345',
        '98765432101',
        '5876543210',
        'abcdefghij',
      ]) {
        expect(Validators.phone(bad), isNotNull, reason: bad);
      }
      expect(Validators.normalisePhone('1234567890'), isNull);
    });
    test('optionalPhone allows blank but checks a value', () {
      expect(Validators.optionalPhone(''), isNull);
      expect(Validators.optionalPhone(null), isNull);
      expect(Validators.optionalPhone('123'), isNotNull);
      expect(Validators.optionalPhone('9876543210'), isNull);
    });
  });

  group('Validators.otp', () {
    test('needs exactly six digits', () {
      expect(Validators.otp('123456'), isNull);
      expect(Validators.otp('12345'), isNotNull);
      expect(Validators.otp('1234567'), isNotNull);
      expect(Validators.otp('12a456'), isNotNull);
      expect(Validators.otp(null), isNotNull);
    });
  });

  test('maskPhone hides the middle digits', () {
    expect(Validators.maskPhone('+919876543210'), '+9198765•••10');
    expect(Validators.maskPhone('123'), '123');
  });
}
