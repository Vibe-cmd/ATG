import 'package:atg/core/models/app_role.dart';
import 'package:atg/core/widgets/atg_logo.dart';
import 'package:atg/core/utils/result.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/app_harness.dart';
import '../helpers/fakes.dart';

Future<void> enter(WidgetTester tester, String label, String text) async {
  final field = find.widgetWithText(TextFormField, label);
  if (field.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      field,
      200,
      scrollable: find.byType(Scrollable).first,
    );
  }
  await tester.ensureVisible(field);
  await tester.enterText(field, text);
}

/// Home, then the avatar, then the "Switch" row on the profile screen.
Future<void> openRoleSwitch(WidgetTester tester) async {
  if (find.text('Switch').evaluate().isEmpty) {
    await tester.tap(find.text('A').first);
    await AppHarness.settle(tester);
  }
  await tapText(tester, 'Switch');
}

Future<void> scrollTo(WidgetTester tester, String text) async {
  await tester.scrollUntilVisible(
    find.text(text),
    200,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pump();
}

Future<void> tapText(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text));
  await tester.tap(find.text(text));
  await AppHarness.settle(tester);
}

void main() {
  group('signed out', () {
    testWidgets('starts on the welcome screen', (tester) async {
      final h = AppHarness();
      await h.pump(tester);
      expect(find.text('Create account'), findsOneWidget);
      expect(find.text('I already have an account'), findsOneWidget);
      await AppHarness.unmount(tester);
    });

    testWidgets('welcome leads to sign-up and login', (tester) async {
      final h = AppHarness();
      await h.pump(tester);
      await tapText(tester, 'Create account');
      expect(find.text('Create your account'), findsOneWidget);
      await tapText(tester, 'Back');
      await tapText(tester, 'I already have an account');
      expect(find.text('Welcome back'), findsOneWidget);
      await AppHarness.unmount(tester);
    });
  });

  group('sign-up', () {
    testWidgets('shows validation messages and does not call the server', (
      tester,
    ) async {
      final h = AppHarness();
      await h.pump(tester);
      await tapText(tester, 'Create account');
      await tapText(tester, 'Continue');
      expect(find.text('Please enter your name'), findsOneWidget);
      expect(find.text('Please enter your email'), findsOneWidget);
      expect(find.text('Please enter your mobile number'), findsOneWidget);
      expect(find.text('Please choose a password'), findsOneWidget);
      expect(h.backend.profiles, isEmpty);
      await AppHarness.unmount(tester);
    });

    testWidgets('rejects a bad phone number and a short password', (
      tester,
    ) async {
      final h = AppHarness();
      await h.pump(tester);
      await tapText(tester, 'Create account');
      await enter(tester, 'Full name', 'Aarav Shah');
      await enter(tester, 'Email', 'aarav@example.com');
      await enter(tester, 'Mobile number', '12345');
      await enter(tester, 'Password (8+ characters)', 'short');
      await tapText(tester, 'Continue');
      expect(
        find.text('Enter a 10 digit Indian mobile number'),
        findsOneWidget,
      );
      expect(find.text('Use at least 8 characters'), findsOneWidget);
      expect(h.backend.profiles, isEmpty);
      await AppHarness.unmount(tester);
    });

    testWidgets(
      'creates the account, sends exactly one OTP, and shows the OTP screen',
      (tester) async {
        final h = AppHarness();
        await h.pump(tester);
        await tapText(tester, 'Create account');
        await enter(tester, 'Full name', 'Aarav Shah');
        await enter(tester, 'Email', 'aarav@example.com');
        await enter(tester, 'Mobile number', '98765 43210');
        await enter(tester, 'Password (8+ characters)', 'supersecret');
        await tapText(tester, 'Continue');

        expect(find.text('Verify your number'), findsOneWidget);
        final id = h.backend.idsByEmail['aarav@example.com']!;
        expect(h.backend.profiles[id]!.phone, '+919876543210');
        expect(h.backend.sms.where((m) => m.toUserId == id), hasLength(1));
        expect(h.backend.lastOtpFor(id), isNotNull);
        await AppHarness.unmount(tester);
      },
    );

    testWidgets('shows the server message when the email is taken', (
      tester,
    ) async {
      final h = AppHarness();
      h.backend.addAccount(email: 'aarav@example.com', password: 'whatever12');
      await h.pump(tester);
      await tapText(tester, 'Create account');
      await enter(tester, 'Full name', 'Aarav Shah');
      await enter(tester, 'Email', 'aarav@example.com');
      await enter(tester, 'Mobile number', '9876543210');
      await enter(tester, 'Password (8+ characters)', 'supersecret');
      await tapText(tester, 'Continue');
      expect(find.text('Email already used.'), findsOneWidget);
      expect(find.text('Create your account'), findsOneWidget);
      await AppHarness.unmount(tester);
    });
  });

  group('OTP', () {
    Future<(AppHarness, String)> signUp(WidgetTester tester) async {
      final h = AppHarness();
      await h.pump(tester);
      await tapText(tester, 'Create account');
      await enter(tester, 'Full name', 'Aarav Shah');
      await enter(tester, 'Email', 'aarav@example.com');
      await enter(tester, 'Mobile number', '9876543210');
      await enter(tester, 'Password (8+ characters)', 'supersecret');
      await tapText(tester, 'Continue');
      return (h, h.backend.idsByEmail['aarav@example.com']!);
    }

    testWidgets(
      'a wrong code is rejected and the user stays on the OTP screen',
      (tester) async {
        final (h, id) = await signUp(tester);
        final real = h.backend.lastOtpFor(id)!;
        final wrong = real == '000000' ? '111111' : '000000';
        await tester.enterText(find.byType(TextField), wrong);
        await AppHarness.settle(tester);
        expect(find.textContaining('not right'), findsOneWidget);
        expect(find.text('Verify your number'), findsOneWidget);
        expect(h.backend.profiles[id]!.phoneVerified, isFalse);
        await AppHarness.unmount(tester);
      },
    );

    testWidgets('the right code verifies the phone and lands on Home', (
      tester,
    ) async {
      final (h, id) = await signUp(tester);
      await tester.enterText(find.byType(TextField), h.backend.lastOtpFor(id)!);
      await AppHarness.settle(tester);
      expect(h.backend.profiles[id]!.phoneVerified, isTrue);
      expect(find.text('Aarav, you’re not alone'), findsOneWidget);
      await AppHarness.unmount(tester);
    });

    testWidgets('five wrong codes lock it until a new code is sent', (
      tester,
    ) async {
      final (h, id) = await signUp(tester);
      final real = h.backend.lastOtpFor(id)!;
      final wrong = real == '000000' ? '111111' : '000000';
      for (var i = 0; i < 5; i++) {
        await tester.enterText(find.byType(TextField), '');
        await tester.enterText(find.byType(TextField), wrong);
        await AppHarness.settle(tester);
      }
      expect(find.textContaining('Too many wrong tries'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '');
      await tester.enterText(find.byType(TextField), real);
      await AppHarness.settle(tester);
      expect(h.backend.profiles[id]!.phoneVerified, isFalse);
      await AppHarness.unmount(tester);
    });

    testWidgets('the inbox shows the code and is reachable before verifying', (
      tester,
    ) async {
      final (h, id) = await signUp(tester);
      await tester.tap(find.textContaining('Open inbox'));
      await AppHarness.settle(tester);
      expect(find.text('SMS inbox'), findsOneWidget);
      expect(find.textContaining(h.backend.lastOtpFor(id)!), findsWidgets);
      await AppHarness.unmount(tester);
    });

    testWidgets('a new SMS pops a toast with the code', (tester) async {
      final (h, id) = await signUp(tester);
      expect(find.text('SMS · ATG'), findsOneWidget);
      expect(find.textContaining(h.backend.lastOtpFor(id)!), findsWidgets);
      await AppHarness.unmount(tester);
    });

    testWidgets('sign-out from the OTP screen returns to welcome', (
      tester,
    ) async {
      final (_, _) = await signUp(tester);
      await tapText(tester, 'Use another account');
      expect(find.text('Create account'), findsOneWidget);
      await AppHarness.unmount(tester);
    });
  });

  group('login', () {
    testWidgets('a wrong password shows a calm message', (tester) async {
      final h = AppHarness();
      h.backend.addAccount(
        email: 'aarav@example.com',
        password: 'supersecret',
        phoneVerified: true,
      );
      await h.pump(tester);
      await tapText(tester, 'I already have an account');
      await enter(tester, 'Email', 'aarav@example.com');
      await enter(tester, 'Password', 'wrongpass');
      await tapText(tester, 'Log in');
      expect(
        find.text('That email and password do not match.'),
        findsOneWidget,
      );
      expect(find.text('Welcome back'), findsOneWidget);
      await AppHarness.unmount(tester);
    });

    testWidgets('a verified user lands on Home', (tester) async {
      final h = AppHarness();
      h.backend.addAccount(
        email: 'aarav@example.com',
        password: 'supersecret',
        phoneVerified: true,
        fullName: 'Aarav Shah',
      );
      await h.pump(tester);
      await tapText(tester, 'I already have an account');
      await enter(tester, 'Email', 'aarav@example.com');
      await enter(tester, 'Password', 'supersecret');
      await tapText(tester, 'Log in');
      expect(find.text('Aarav, you’re not alone'), findsOneWidget);
      await AppHarness.unmount(tester);
    });

    testWidgets(
      'an unverified user is sent to the OTP screen and gets one code',
      (tester) async {
        final h = AppHarness();
        final id = h.backend.addAccount(
          email: 'aarav@example.com',
          password: 'supersecret',
        );
        await h.pump(tester);
        await tapText(tester, 'I already have an account');
        await enter(tester, 'Email', 'aarav@example.com');
        await enter(tester, 'Password', 'supersecret');
        await tapText(tester, 'Log in');
        expect(find.text('Verify your number'), findsOneWidget);
        expect(h.backend.sms.where((m) => m.toUserId == id), hasLength(1));
        await AppHarness.unmount(tester);
      },
    );

    testWidgets('a network failure shows a calm message', (tester) async {
      final h = AppHarness();
      h.backend.nextAuthFailure = const Failure(
        FailureKind.network,
        'We could not reach the server. Check your internet connection and try again.',
      );
      await h.pump(tester);
      await tapText(tester, 'I already have an account');
      await enter(tester, 'Email', 'aarav@example.com');
      await enter(tester, 'Password', 'supersecret');
      await tapText(tester, 'Log in');
      expect(find.textContaining('could not reach the server'), findsOneWidget);
      await AppHarness.unmount(tester);
    });
  });

  group('returning user (stored session)', () {
    testWidgets(
      'a verified user with a stored session opens straight on Home',
      (tester) async {
        final h = AppHarness();
        final id = h.backend.addAccount(
          email: 'aarav@example.com',
          password: 'x12345678',
          phoneVerified: true,
          fullName: 'Aarav Shah',
        );
        h.backend.currentUserId = id;
        await h.pump(tester);
        expect(find.text('Aarav, you’re not alone'), findsOneWidget);
        expect(find.text('Create account'), findsNothing);
        await AppHarness.unmount(tester);
      },
    );

    testWidgets('a profile that fails to load shows a retry, not a crash', (
      tester,
    ) async {
      final backend = FakeBackend();
      final id = backend.addAccount(
        email: 'aarav@example.com',
        password: 'x12345678',
        phoneVerified: true,
        fullName: 'Aarav Shah',
      );
      backend.currentUserId = id;
      final h = AppHarness(
        backend: backend,
        profileRepoSetup: (repo) => repo.nextFetchFailure = const Failure(
          FailureKind.network,
          'We could not reach the server.',
        ),
      );
      await h.pump(tester);
      expect(find.text('We could not reach the server.'), findsOneWidget);
      await tester.tap(find.text('Try again'));
      await AppHarness.settle(tester);
      expect(find.text('Aarav, you’re not alone'), findsOneWidget);
      await AppHarness.unmount(tester);
    });
  });

  group('profile and roles', () {
    Future<AppHarness> signedInAs(
      WidgetTester tester, {
      List<AppRole> roles = const [AppRole.client],
    }) async {
      final h = AppHarness();
      final id = h.backend.addAccount(
        email: 'aarav@example.com',
        password: 'x12345678',
        phoneVerified: true,
        fullName: 'Aarav Shah',
        roles: roles,
      );
      h.backend.currentUserId = id;
      await h.pump(tester);
      return h;
    }

    testWidgets('profile shows the verified number and saves edits', (
      tester,
    ) async {
      final h = await signedInAs(tester);
      await tester.tap(find.text('A').first);
      await AppHarness.settle(tester);
      expect(find.text('Verified'), findsOneWidget);
      await enter(tester, 'Full name', 'Aarav S');
      await enter(tester, 'Trusted contact mobile', '99999 88888');
      await scrollTo(tester, 'Save changes');
      await tester.tap(find.text('Save changes'));
      await AppHarness.settle(tester);
      final p = h.backend.profiles.values.single;
      expect(p.fullName, 'Aarav S');
      expect(p.emergencyContactPhone, '+919999988888');
      expect(find.text('Saved.'), findsOneWidget);
      await AppHarness.unmount(tester);
    });

    testWidgets('profile refuses an invalid trusted contact number', (
      tester,
    ) async {
      final h = await signedInAs(tester);
      await tester.tap(find.text('A').first);
      await AppHarness.settle(tester);
      await enter(tester, 'Trusted contact mobile', '123');
      await scrollTo(tester, 'Save changes');
      await tester.tap(find.text('Save changes'));
      await AppHarness.settle(tester);
      expect(
        find.text('Enter a 10 digit Indian mobile number'),
        findsOneWidget,
      );
      expect(h.backend.profiles.values.single.emergencyContactPhone, isNull);
      await AppHarness.unmount(tester);
    });

    testWidgets('a client sees only the Client role in the switch sheet', (
      tester,
    ) async {
      await signedInAs(tester);
      await openRoleSwitch(tester);
      expect(find.text('Admin'), findsNothing);
      expect(find.text('Mechanic'), findsNothing);
      // A client is offered registration instead of Mechanic mode.
      expect(find.text('Register as a mechanic'), findsOneWidget);
      await AppHarness.unmount(tester);
    });

    testWidgets('an admin account can switch to Admin mode and back', (
      tester,
    ) async {
      final h = await signedInAs(
        tester,
        roles: [AppRole.client, AppRole.admin],
      );
      await openRoleSwitch(tester);
      expect(find.text('Admin'), findsOneWidget);
      await tester.tap(find.text('Admin'));
      await AppHarness.settle(tester);
      expect(h.backend.profiles.values.single.activeRole, AppRole.admin);
      expect(find.text('Verification queue'), findsOneWidget);

      await tapText(tester, 'Switch role');
      await tester.tap(find.text('Client'));
      await AppHarness.settle(tester);
      expect(h.backend.profiles.values.single.activeRole, AppRole.client);
      expect(find.text('Aarav, you’re not alone'), findsOneWidget);
      await AppHarness.unmount(tester);
    });

    testWidgets('log out returns to welcome', (tester) async {
      await signedInAs(tester);
      await tester.tap(find.text('A').first);
      await AppHarness.settle(tester);
      await scrollTo(tester, 'Log out');
      await tester.tap(find.text('Log out'));
      await AppHarness.settle(tester);
      expect(find.text('Create account'), findsOneWidget);
      await AppHarness.unmount(tester);
    });
  });

  group('demo menu and tools', () {
    testWidgets('the fake call sheet appears for a test call and never dials', (
      tester,
    ) async {
      final h = AppHarness();
      await h.pump(tester);
      // Reach /demo via a long press on the logo.
      await tester.longPress(find.byType(AtgLogo).first);
      await AppHarness.settle(tester);
      expect(find.text('Demo Director'), findsOneWidget);
      await scrollTo(tester, 'Test call to 112');
      await tester.tap(find.text('Test call to 112'));
      await AppHarness.settle(tester);
      expect(find.text('Emergency 112'), findsOneWidget);
      expect(find.textContaining('no real number is dialled'), findsOneWidget);
      await tester.tap(find.text('End call'));
      await AppHarness.settle(tester);
      expect(find.text('Emergency 112'), findsNothing);
      await AppHarness.unmount(tester);
    });

    testWidgets('check connection reports success', (tester) async {
      final h = AppHarness();
      await h.pump(tester);
      await tester.longPress(find.byType(AtgLogo).first);
      await AppHarness.settle(tester);
      await scrollTo(tester, 'Check connection');
      await tester.tap(find.text('Check connection'));
      await AppHarness.settle(tester);
      expect(find.textContaining('ping() answered in 42 ms'), findsOneWidget);
      await AppHarness.unmount(tester);
    });

    testWidgets('picking an area moves the simulated position', (tester) async {
      final h = AppHarness();
      await h.pump(tester);
      await tester.longPress(find.byType(AtgLogo).first);
      await AppHarness.settle(tester);
      await scrollTo(tester, 'Katraj');
      await tester.tap(find.text('Katraj'));
      await AppHarness.settle(tester);
      expect(find.textContaining('Katraj · 18.4575, 73.8677'), findsOneWidget);
      await AppHarness.unmount(tester);
    });

    testWidgets('the gallery builds every widget without errors', (
      tester,
    ) async {
      final h = AppHarness();
      await h.pump(tester);
      await tester.longPress(find.byType(AtgLogo).first);
      await AppHarness.settle(tester);
      await scrollTo(tester, 'Component gallery');
      await tapText(tester, 'Component gallery');
      expect(
        find.text('Glass Haven widgets, as used across the app.'),
        findsOneWidget,
      );
      // Scroll the whole page so every lazily built widget is laid out; any
      // overflow or build error fails the test.
      for (var i = 0; i < 8; i++) {
        await tester.drag(find.byType(ListView), const Offset(0, -500));
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('LAST ACTION'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await AppHarness.unmount(tester);
    });
  });
}
