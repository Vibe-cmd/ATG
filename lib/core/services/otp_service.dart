import 'dart:math';

import '../models/sms_message.dart';
import 'sms_service.dart';

enum OtpResult { ok, wrong, expired, tooManyAttempts, noCodeSent }

/// Phone verification. Real SMS OTP is out of scope (DESIGN.md "Later"), so
/// the simulated version sends the code to the in-app inbox.
abstract interface class OtpService {
  /// True while a sent code is still valid, so a screen can avoid sending a
  /// second SMS when it is rebuilt or reopened.
  bool get hasActiveCode;

  Future<void> send({required String userId, required String phone});
  OtpResult verify(String code);
}

class SimulatedOtpService implements OtpService {
  SimulatedOtpService(
    this._sms, {
    Random? random,
    DateTime Function()? clock,
    this.validFor = const Duration(minutes: 5),
    this.maxAttempts = 5,
  }) : _random = random ?? Random.secure(),
       _clock = clock ?? DateTime.now;

  final SmsService _sms;
  final Random _random;
  final DateTime Function() _clock;
  final Duration validFor;
  final int maxAttempts;

  String? _code;
  DateTime? _sentAt;
  int _attempts = 0;

  @override
  bool get hasActiveCode {
    final sentAt = _sentAt;
    return _code != null &&
        sentAt != null &&
        _clock().difference(sentAt) <= validFor &&
        _attempts < maxAttempts;
  }

  @override
  Future<void> send({required String userId, required String phone}) async {
    final code = (100000 + _random.nextInt(900000)).toString();
    await _sms.send(
      toUserId: userId,
      toPhone: phone,
      body:
          'Your ATG verification code is $code. It is valid for '
          '${validFor.inMinutes} minutes. Do not share it.',
      kind: SmsKind.otp,
    );
    // Only remember the new code once it was delivered to the inbox.
    _code = code;
    _sentAt = _clock();
    _attempts = 0;
  }

  @override
  OtpResult verify(String code) {
    final expected = _code;
    final sentAt = _sentAt;
    if (expected == null || sentAt == null) return OtpResult.noCodeSent;
    if (_clock().difference(sentAt) > validFor) return OtpResult.expired;
    if (_attempts >= maxAttempts) return OtpResult.tooManyAttempts;
    if (code.trim() == expected) {
      _code = null;
      return OtpResult.ok;
    }
    _attempts++;
    return _attempts >= maxAttempts
        ? OtpResult.tooManyAttempts
        : OtpResult.wrong;
  }
}

/// Real SMS OTP (for example Firebase Phone Auth). Not built.
class LiveOtpService implements OtpService {
  @override
  bool get hasActiveCode => false;

  @override
  Future<void> send({required String userId, required String phone}) =>
      throw UnimplementedError('Real OTP is not built.');

  @override
  OtpResult verify(String code) =>
      throw UnimplementedError('Real OTP is not built.');
}
