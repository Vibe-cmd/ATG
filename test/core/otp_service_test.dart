import 'dart:math';

import 'package:atg/core/models/sms_message.dart';
import 'package:atg/core/services/otp_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fakes.dart';

void main() {
  late RecordingSmsService sms;
  late DateTime now;
  late SimulatedOtpService otp;

  setUp(() {
    sms = RecordingSmsService();
    now = DateTime(2026, 12, 15, 10);
    otp = SimulatedOtpService(sms, random: Random(7), clock: () => now);
  });

  String sentCode() =>
      RegExp(r'\d{6}').firstMatch(sms.sent.last.body)!.group(0)!;

  test(
    'send writes a 6 digit code to the SMS service as an OTP message',
    () async {
      await otp.send(userId: 'u1', phone: '+919876543210');
      expect(sms.sent, hasLength(1));
      final sent = sms.sent.single;
      expect(sent.userId, 'u1');
      expect(sent.phone, '+919876543210');
      expect(sent.kind, SmsKind.otp);
      expect(sentCode(), matches(RegExp(r'^\d{6}$')));
      expect(sent.body, contains('ATG'));
    },
  );

  test('the right code verifies once, then the code is used up', () async {
    await otp.send(userId: 'u1', phone: '+919876543210');
    final code = sentCode();
    expect(otp.verify(code), OtpResult.ok);
    expect(otp.hasActiveCode, isFalse);
    expect(otp.verify(code), OtpResult.noCodeSent);
  });

  test('a wrong code is rejected and does not use up the real code', () async {
    await otp.send(userId: 'u1', phone: '+919876543210');
    final code = sentCode();
    final wrong = code == '000000' ? '111111' : '000000';
    expect(otp.verify(wrong), OtpResult.wrong);
    expect(otp.hasActiveCode, isTrue);
    expect(otp.verify(code), OtpResult.ok);
  });

  test('surrounding spaces in the entered code are ignored', () async {
    await otp.send(userId: 'u1', phone: '+919876543210');
    expect(otp.verify(' ${sentCode()} '), OtpResult.ok);
  });

  test('verify before any send reports that no code was sent', () {
    expect(otp.hasActiveCode, isFalse);
    expect(otp.verify('123456'), OtpResult.noCodeSent);
  });

  test('five wrong tries lock the code, even for the right digits', () async {
    await otp.send(userId: 'u1', phone: '+919876543210');
    final code = sentCode();
    final wrong = code == '000000' ? '111111' : '000000';
    for (var i = 0; i < 4; i++) {
      expect(otp.verify(wrong), OtpResult.wrong);
    }
    expect(otp.verify(wrong), OtpResult.tooManyAttempts);
    expect(otp.hasActiveCode, isFalse);
    expect(otp.verify(code), OtpResult.tooManyAttempts);
  });

  test('a code expires after five minutes', () async {
    await otp.send(userId: 'u1', phone: '+919876543210');
    final code = sentCode();
    now = now.add(const Duration(minutes: 5));
    expect(otp.hasActiveCode, isTrue);
    now = now.add(const Duration(seconds: 1));
    expect(otp.hasActiveCode, isFalse);
    expect(otp.verify(code), OtpResult.expired);
  });

  test('sending again replaces the code and resets the attempts', () async {
    await otp.send(userId: 'u1', phone: '+919876543210');
    final first = sentCode();
    final wrong = first == '000000' ? '111111' : '000000';
    otp.verify(wrong);
    await otp.send(userId: 'u1', phone: '+919876543210');
    final second = sentCode();
    expect(sms.sent, hasLength(2));
    if (second != first) expect(otp.verify(first), OtpResult.wrong);
    expect(otp.verify(second), OtpResult.ok);
  });

  test('if delivery fails no code is remembered', () async {
    sms.failWith = StateError('network down');
    await expectLater(
      otp.send(userId: 'u1', phone: '+919876543210'),
      throwsA(isA<StateError>()),
    );
    expect(otp.hasActiveCode, isFalse);
    expect(otp.verify('123456'), OtpResult.noCodeSent);
  });

  test('the live OTP service is a stub that throws', () {
    expect(() => LiveOtpService().verify('1'), throwsUnimplementedError);
  });
}
