/// Pure form validators. Each returns an error message, or null when valid.
abstract final class Validators {
  static final _email = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$');

  static String? fullName(String? value) {
    final v = (value ?? '').trim();
    if (v.isEmpty) return 'Please enter your name';
    if (v.length < 2) return 'That name looks too short';
    return null;
  }

  static String? email(String? value) {
    final v = (value ?? '').trim();
    if (v.isEmpty) return 'Please enter your email';
    if (!_email.hasMatch(v)) return 'Enter a valid email like name@example.com';
    return null;
  }

  static String? password(String? value) {
    final v = value ?? '';
    if (v.isEmpty) return 'Please choose a password';
    if (v.length < 8) return 'Use at least 8 characters';
    return null;
  }

  /// Indian mobile number: 10 digits starting 6 to 9, optional +91 or 0.
  static String? phone(String? value) {
    final digits = normalisePhone(value);
    if ((value ?? '').trim().isEmpty) return 'Please enter your mobile number';
    if (digits == null) return 'Enter a 10 digit Indian mobile number';
    return null;
  }

  static String? optionalPhone(String? value) =>
      (value ?? '').trim().isEmpty ? null : phone(value);

  /// A vehicle registration plate such as `MH12 AB 4521` or `MH 12 A 1234`:
  /// letters and digits (spaces and dashes allowed), 6 to 12 characters.
  static String? regNumber(String? value) {
    final v = (value ?? '').trim();
    if (v.isEmpty) return 'Please enter the registration number';
    final compact = v.replaceAll(RegExp(r'[\s-]'), '');
    if (!RegExp(r'^[A-Za-z0-9]{6,12}$').hasMatch(compact) ||
        !RegExp(r'[A-Za-z]').hasMatch(compact) ||
        !RegExp(r'\d').hasMatch(compact)) {
      return 'Enter a plate like MH12 AB 4521';
    }
    return null;
  }

  /// A required short text field (make, model, workshop name).
  static String? Function(String?) required(String what, {int min = 1}) =>
      (value) {
        final v = (value ?? '').trim();
        if (v.isEmpty) return 'Please enter $what';
        if (v.length < min) return 'That $what looks too short';
        return null;
      };

  /// Optional model year between 1980 and next year.
  static String? Function(String?) year(DateTime now) => (value) {
    final v = (value ?? '').trim();
    if (v.isEmpty) return null;
    final y = int.tryParse(v);
    if (y == null || y < 1980 || y > now.year + 1) {
      return 'Enter a year between 1980 and ${now.year + 1}';
    }
    return null;
  };

  /// Whole years of experience, 0 to 60.
  static String? experienceYears(String? value) {
    final v = (value ?? '').trim();
    if (v.isEmpty) return 'Enter 0 if you are just starting';
    final n = int.tryParse(v);
    if (n == null || n < 0 || n > 60) return 'Enter a number from 0 to 60';
    return null;
  }

  static String? otp(String? value) {
    final v = (value ?? '').trim();
    if (v.length != 6 || int.tryParse(v) == null) {
      return 'Enter the 6 digit code';
    }
    return null;
  }

  /// Returns the number as `+91XXXXXXXXXX`, or null if it is not valid.
  static String? normalisePhone(String? value) {
    var digits = (value ?? '').replaceAll(RegExp(r'[\s\-()]'), '');
    if (digits.startsWith('+91')) {
      digits = digits.substring(3);
    } else if (digits.startsWith('91') && digits.length == 12) {
      digits = digits.substring(2);
    } else if (digits.startsWith('0') && digits.length == 11) {
      digits = digits.substring(1);
    }
    if (!RegExp(r'^[6-9]\d{9}$').hasMatch(digits)) return null;
    return '+91$digits';
  }

  /// `+91 98••• ••521` style, for showing where a code was sent.
  static String maskPhone(String phone) {
    if (phone.length < 6) return phone;
    return '${phone.substring(0, phone.length - 5)}•••${phone.substring(phone.length - 2)}';
  }
}
