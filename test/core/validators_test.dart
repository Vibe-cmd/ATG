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

  group('Validators.regNumber', () {
    test('accepts common Indian plates, with or without spaces', () {
      for (final ok in [
        'MH12 AB 4521',
        'mh12ab4521',
        'MH-12-AB-4521',
        'MH 14 1234',
        'DL1CAB1234',
      ]) {
        expect(Validators.regNumber(ok), isNull, reason: ok);
      }
    });
    test('refuses blanks, too short, all letters or all digits', () {
      expect(Validators.regNumber(''), isNotNull);
      expect(Validators.regNumber(null), isNotNull);
      expect(Validators.regNumber('MH12'), isNotNull);
      expect(Validators.regNumber('ABCDEFGH'), isNotNull);
      expect(Validators.regNumber('12345678'), isNotNull);
      expect(Validators.regNumber('MH12 AB 4521 9999 X'), isNotNull);
    });
  });

  group('Validators.required', () {
    test('names what is missing and honours the minimum length', () {
      final v = Validators.required('the make');
      expect(v(''), 'Please enter the make');
      expect(v('   '), 'Please enter the make');
      expect(v(null), 'Please enter the make');
      expect(v('Tata'), isNull);
      expect(Validators.required('the name', min: 3)('ab'), isNotNull);
      expect(Validators.required('the name', min: 3)('abc'), isNull);
    });
  });

  group('Validators.year', () {
    final v = Validators.year(DateTime(2026, 12, 15));
    test('is optional', () {
      expect(v(''), isNull);
      expect(v(null), isNull);
    });
    test('accepts 1980 up to next year', () {
      expect(v('1980'), isNull);
      expect(v('2019'), isNull);
      expect(v('2027'), isNull);
    });
    test('refuses nonsense, old and far-future years', () {
      expect(v('1979'), isNotNull);
      expect(v('2028'), isNotNull);
      expect(v('20x9'), isNotNull);
      expect(v('99'), isNotNull);
    });
  });

  group('Validators.experienceYears', () {
    test('needs a whole number from 0 to 60', () {
      expect(Validators.experienceYears('0'), isNull);
      expect(Validators.experienceYears('9'), isNull);
      expect(Validators.experienceYears('60'), isNull);
      expect(Validators.experienceYears(''), isNotNull);
      expect(Validators.experienceYears('61'), isNotNull);
      expect(Validators.experienceYears('-1'), isNotNull);
      expect(Validators.experienceYears('2.5'), isNotNull);
    });
  });

  test('maskPhone hides the middle digits', () {
    expect(Validators.maskPhone('+919876543210'), '+9198765•••10');
    expect(Validators.maskPhone('123'), '123');
  });
}
