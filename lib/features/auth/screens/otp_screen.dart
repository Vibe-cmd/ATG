import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_routes.dart';
import '../../../core/services/otp_service.dart';
import '../../../core/services/providers.dart';
import '../../../core/services/session_providers.dart';
import '../../../core/theme/atg_theme.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/utils/validators.dart';
import '../../../core/widgets/glass/glass.dart';
import '../../inbox/providers/inbox_providers.dart';
import '../widgets/auth_scaffold.dart';

/// Step 2 of 2: verify the mobile number with a simulated OTP. The code is
/// written to `sms_outbox`; a toast and the inbox screen show it.
class OtpScreen extends ConsumerStatefulWidget {
  const OtpScreen({super.key});

  @override
  ConsumerState<OtpScreen> createState() => _OtpScreenState();
}

class _OtpScreenState extends ConsumerState<OtpScreen> {
  static const _resendCooldown = 30;

  final _code = TextEditingController();
  final _focus = FocusNode();
  bool _sending = false;
  bool _verifying = false;
  String? _error;
  int _cooldown = 0;
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    // Send exactly one code when we arrive without a valid one (for example a
    // user who logged in before verifying their number).
    WidgetsBinding.instance.addPostFrameCallback((_) => _sendIfNeeded());
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _code.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _sendIfNeeded() async {
    if (!mounted || ref.read(otpServiceProvider).hasActiveCode) return;
    await _send();
  }

  Future<void> _send() async {
    final profile = ref.read(profileProvider).value;
    if (profile == null || _sending) return;
    final phone = profile.phone;
    if (phone == null || phone.isEmpty) {
      setState(
        () => _error = 'No mobile number on this account. Please log out and sign up again.',
      );
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await ref.read(otpServiceProvider).send(userId: profile.id, phone: phone);
      if (!mounted) return;
      _startCooldown();
    } on Exception {
      if (mounted) {
        setState(
          () => _error =
              'Could not send the code. Check your connection and try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  void _startCooldown() {
    _ticker?.cancel();
    setState(() => _cooldown = _resendCooldown);
    _ticker = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() => _cooldown--);
      if (_cooldown <= 0) t.cancel();
    });
  }

  Future<void> _verify() async {
    if (_verifying) return;
    final invalid = Validators.otp(_code.text);
    if (invalid != null) {
      setState(() => _error = invalid);
      return;
    }
    switch (ref.read(otpServiceProvider).verify(_code.text)) {
      case OtpResult.ok:
        setState(() {
          _verifying = true;
          _error = null;
        });
        final result = await ref
            .read(profileProvider.notifier)
            .updateDetails(phoneVerified: true);
        if (!mounted) return;
        // On success the router redirects to the role home by itself.
        result.when(
          ok: (_) {},
          err: (f) => setState(() {
            _verifying = false;
            _error = f.message;
          }),
        );
      case OtpResult.wrong:
        _code.clear();
        setState(
          () => _error =
              'That code is not right. Please check the SMS and try again.',
        );
      case OtpResult.expired:
        setState(
          () => _error = 'That code has expired. Tap "Send a new code".',
        );
      case OtpResult.tooManyAttempts:
        setState(() => _error = 'Too many wrong tries. Tap "Send a new code".');
      case OtpResult.noCodeSent:
        setState(
          () => _error = 'No code has been sent yet. Tap "Send a new code".',
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(profileProvider).value;
    final unread = ref.watch(unreadSmsCountProvider);
    final phone = profile?.phone;
    final canResend = !_sending && _cooldown <= 0;

    return AuthScaffold(
      showBack: false,
      title: 'Verify your number',
      subtitle: phone == null
          ? 'We will send a 6 digit code to your mobile.'
          : 'We sent a 6 digit code to ${Validators.maskPhone(phone)}.',
      children: [
        GlassCard(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(13),
                  gradient: const LinearGradient(colors: AtgColors.botGradient),
                ),
                child: const Icon(
                  Icons.sms_rounded,
                  color: Colors.white,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Demo mode: no real SMS is sent. Your code is in the in-app inbox.',
                  style: AtgText.body(size: 13),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Align(
          alignment: Alignment.centerLeft,
          child: GlassPill(
            label: unread > 0 ? 'Open inbox ($unread new)' : 'Open inbox',
            icon: Icons.inbox_rounded,
            onTap: () => context.push(AppRoutes.inbox),
          ),
        ),
        const SizedBox(height: 18),
        GlassCard(
          padding: const EdgeInsets.all(18),
          child: TextField(
            controller: _code,
            focusNode: _focus,
            autofocus: true,
            keyboardType: TextInputType.number,
            textAlign: TextAlign.center,
            maxLength: 6,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            style: AtgText.headline(34).copyWith(letterSpacing: 10),
            onSubmitted: (_) => _verify(),
            onChanged: (v) {
              if (_error != null) setState(() => _error = null);
              if (v.length == 6) _verify();
            },
            decoration: const InputDecoration(
              counterText: '',
              hintText: '••••••',
              labelText: '6 digit code',
              floatingLabelAlignment: FloatingLabelAlignment.center,
            ),
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: 14),
          ErrorCard(message: _error!),
        ],
        const SizedBox(height: 20),
        PrimaryCta(
          label: 'Verify and continue',
          icon: Icons.check_rounded,
          loading: _verifying,
          onPressed: _verify,
        ),
        const SizedBox(height: 14),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 10,
          runSpacing: 10,
          children: [
            GlassPill(
              label: _sending
                  ? 'Sending…'
                  : _cooldown > 0
                  ? 'Send a new code in ${_cooldown}s'
                  : 'Send a new code',
              icon: Icons.refresh_rounded,
              onTap: canResend ? _send : null,
            ),
            GlassPill(
              label: 'Use another account',
              icon: Icons.logout_rounded,
              onTap: () => ref.read(authRepositoryProvider).signOut(),
            ),
          ],
        ),
      ],
    );
  }
}
