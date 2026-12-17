import '../../../core/models/demo.dart';
import '../../../core/services/auth_repository.dart';
import '../../../core/utils/result.dart';

/// What happened when the Director tried to sign in as a demo account.
class DemoSignIn {
  const DemoSignIn.ok({this.created = false}) : message = null;
  const DemoSignIn.failed(this.message) : created = false;

  /// True when the account did not exist and was created just now.
  final bool created;
  final String? message;

  bool get isOk => message == null;
}

/// Signs in as one of the fictional demo accounts, creating it the first time.
/// The password and the email domain come from the build config; nothing here
/// is a secret.
class DemoAccountService {
  const DemoAccountService({
    required this.auth,
    required this.password,
    required this.domain,
  });

  final AuthRepository auth;
  final String password;
  final String domain;

  Future<DemoSignIn> signInAs(DemoAccount account) async {
    if (password.length < 8) {
      return const DemoSignIn.failed(
        'DEMO_PASSWORD is not set (8 characters or more). Add it to '
        'env/dev.json and rebuild.',
      );
    }
    final email = account.email(domain);
    final first = await auth.signIn(email: email, password: password);
    if (first case Ok()) return const DemoSignIn.ok();

    final failure = first.failureOrNull;
    if (failure == null || failure.kind != FailureKind.invalidCredentials) {
      return DemoSignIn.failed(failure?.message ?? 'Sign-in failed.');
    }

    // Unknown account or a different password: try to create it.
    final made = await auth.signUp(
      email: email,
      password: password,
      fullName: account.label,
      phone: account.phone,
    );
    switch (made) {
      case Ok():
        final again = await auth.signIn(email: email, password: password);
        return again is Ok
            ? const DemoSignIn.ok(created: true)
            : DemoSignIn.failed(
                again.failureOrNull?.message ?? 'Sign-in failed.',
              );
      case Err(:final failure):
        return DemoSignIn.failed(
          failure.kind == FailureKind.emailTaken
              ? '${account.handle} exists with a different password. Use the '
                    'password it was created with, or reset it in the '
                    'Supabase dashboard.'
              : failure.message,
        );
    }
  }
}
