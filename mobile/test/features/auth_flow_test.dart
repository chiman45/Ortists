import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ortists/app/app.dart';
import 'package:ortists/core/auth/auth_repository.dart';
import 'package:ortists/core/auth/session.dart';
import 'package:ortists/core/theme/ort_icons.dart';
import 'package:ortists/core/theme/tokens.dart';
import 'package:ortists/data/models/profile.dart';
import 'package:ortists/data/repositories/post_repository.dart';
import 'package:ortists/data/repositories/settings_repository.dart';
import 'package:ortists/data/repositories/profile_repository.dart';
import 'package:ortists/features/auth/screens/phone_screen.dart';
import 'package:ortists/features/auth/screens/welcome_screen.dart';
import 'package:ortists/features/auth/widgets/login_prompt.dart';

import '../helpers/fakes.dart';

const _ready = Profile(clerkId: 'user_1', agreementVersion: 'v2', phone: '9876543210');

void main() {
  late FakeAuthRepository auth;
  late FakeProfileRepository profiles;
  late FakeSettingsRepository settings;

  Future<void> pumpApp(WidgetTester tester, {Profile? profile, bool signedIn = false}) async {
    auth = FakeAuthRepository(user: signedIn ? testUser : null);
    profiles = FakeProfileRepository(profile: profile);
    settings = FakeSettingsRepository();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(auth),
          profileRepositoryProvider.overrideWithValue(profiles),
          postRepositoryProvider.overrideWithValue(FakePostRepository()),
          settingsRepositoryProvider.overrideWithValue(settings),
        ],
        child: const OrtistsApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> openLogin(WidgetTester tester) async {
    await tester.tap(find.byKey(const ValueKey(OrtGlyph.profile)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('account-login')));
    await tester.pumpAndSettle();
  }

  Future<void> submit(WidgetTester tester) async {
    await tester.ensureVisible(find.byKey(const Key('submit')));
    await tester.tap(find.byKey(const Key('submit')));
    await tester.pumpAndSettle();
  }

  String? errorText(WidgetTester tester) {
    final f = find.byKey(const Key('auth-error'));
    return f.evaluate().isEmpty ? null : tester.widget<Text>(f).data;
  }

  group('log in', () {
    testWidgets('guest logs in from the Profile tab and lands back on it, signed in', (tester) async {
      await pumpApp(tester, profile: _ready);
      await openLogin(tester);

      await tester.enterText(find.byKey(const Key('email')), 'asha@example.com');
      await tester.enterText(find.byKey(const Key('password')), 'secret123');
      await submit(tester);

      expect(auth.calls, ['signIn asha@example.com']);
      expect(find.byKey(const Key('profile-menu')), findsOneWidget);
    });

    testWidgets('validates before calling the server, and shows server errors', (tester) async {
      await pumpApp(tester, profile: _ready);
      await openLogin(tester);

      await submit(tester);
      expect(errorText(tester), 'Enter your email address.');
      expect(auth.calls, isEmpty);

      auth.signInError = 'Password is incorrect.';
      await tester.enterText(find.byKey(const Key('email')), 'asha@example.com');
      await tester.enterText(find.byKey(const Key('password')), 'wrong');
      await submit(tester);
      expect(errorText(tester), 'Password is incorrect.');
    });

    testWidgets('asks for the emailed code when the login service wants one', (tester) async {
      await pumpApp(tester, profile: _ready);
      await openLogin(tester);
      auth.signInResult = SignInResult.needsEmailCode;

      await tester.enterText(find.byKey(const Key('email')), 'asha@example.com');
      await tester.enterText(find.byKey(const Key('password')), 'secret123');
      await submit(tester);
      expect(find.text('Check your email'), findsOneWidget);

      await tester.enterText(find.byKey(const Key('code')), '123456');
      await tester.pump();
      await tester.tap(find.byKey(const Key('verify')));
      await tester.pumpAndSettle();

      expect(auth.calls.last, 'verifySignInCode 123456');
      expect(find.byKey(const Key('profile-menu')), findsOneWidget);
    });

    testWidgets('logs in without a password using an emailed code', (tester) async {
      await pumpApp(tester, profile: _ready);
      await openLogin(tester);

      // Something typed on the password page is NOT used for the code login
      await tester.enterText(find.byKey(const Key('email')), 'other@example.com');
      await tester.ensureVisible(find.byKey(const Key('email-code')));
      await tester.tap(find.byKey(const Key('email-code')));
      await tester.pumpAndSettle();

      // Its own page: only an email field, no password
      expect(find.text('Log in with an email code'), findsOneWidget);
      expect(find.byKey(const Key('password')), findsNothing);
      expect(find.byKey(const Key('email')), findsNothing);
      await tester.tap(find.byKey(const Key('send-code')));
      await tester.pumpAndSettle();
      expect(errorText(tester), 'Enter your email address.');
      expect(auth.calls, isEmpty);

      await tester.enterText(find.byKey(const Key('code-email')), 'asha@gmail.com');
      await tester.tap(find.byKey(const Key('send-code')));
      await tester.pumpAndSettle();
      expect(auth.calls.last, 'sendSignInCode asha@gmail.com');
      expect(find.text('Check your email'), findsOneWidget);
      expect(find.byKey(const Key('resend-code')), findsOneWidget);

      await tester.enterText(find.byKey(const Key('code')), '654321');
      await tester.pump();
      await tester.tap(find.byKey(const Key('verify')));
      await tester.pumpAndSettle();

      expect(auth.calls.last, 'verifySignInCode 654321');
      expect(find.byKey(const Key('profile-menu')), findsOneWidget);
    });

    testWidgets('continue with Google logs in; closing the picker is not an error', (tester) async {
      await pumpApp(tester, profile: _ready);
      await openLogin(tester);

      auth.googlePicks = false;
      await tester.tap(find.byKey(const Key('google')));
      await tester.pumpAndSettle();
      expect(auth.calls, ['signInWithGoogle']);
      expect(errorText(tester), isNull);
      expect(find.byKey(const Key('google')), findsOneWidget); // still on the login page

      auth.googlePicks = true;
      await tester.tap(find.byKey(const Key('google')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('profile-menu')), findsOneWidget);
    });

    testWidgets('forgot password: email a code, set a new password, signed in', (tester) async {
      await pumpApp(tester, profile: _ready);
      await openLogin(tester);

      await tester.tap(find.byKey(const Key('forgot-password')));
      await tester.pumpAndSettle();
      expect(find.text('Reset your password'), findsOneWidget);
      expect(find.byKey(const Key('password')), findsNothing);

      await tester.enterText(find.byKey(const Key('reset-email')), 'asha@gmail.com');
      await tester.tap(find.byKey(const Key('send-reset')));
      await tester.pumpAndSettle();
      expect(auth.calls.last, 'sendPasswordResetCode asha@gmail.com');
      expect(find.text('Set a new password'), findsOneWidget);

      await tester.enterText(find.byKey(const Key('reset-code')), '123456');
      await tester.enterText(find.byKey(const Key('new-password')), 'short');
      await tester.ensureVisible(find.byKey(const Key('save-password')));
      await tester.tap(find.byKey(const Key('save-password')));
      await tester.pumpAndSettle();
      expect(errorText(tester), 'Password must be at least 8 characters.');

      await tester.enterText(find.byKey(const Key('new-password')), 'a-long-password');
      await tester.tap(find.byKey(const Key('save-password')));
      await tester.pumpAndSettle();
      expect(auth.calls.last, 'resetPassword 123456');
      expect(find.byKey(const Key('profile-menu')), findsOneWidget);
    });

    testWidgets('log out returns to the guest view', (tester) async {
      await pumpApp(tester, profile: _ready, signedIn: true);
      await tester.tap(find.byKey(const ValueKey(OrtGlyph.profile)));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('profile-menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('logout')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('logout-confirm')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('account-login')), findsOneWidget);
    });

    Future<void> openSettings(WidgetTester tester) async {
      await tester.tap(find.byKey(const ValueKey(OrtGlyph.profile)));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('profile-menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('open-settings')));
      await tester.pumpAndSettle();
    }

    testWidgets('settings: notification switches save, and a failed save is put back', (tester) async {
      await pumpApp(tester, profile: _ready, signedIn: true);
      await openSettings(tester);
      expect(find.text('asha@example.com'), findsOneWidget);

      await tester.tap(find.byKey(const Key('notif-likes')));
      await tester.pumpAndSettle();
      expect(settings.prefs['likes'], isFalse);
      expect(settings.prefs['marketing'], isFalse); // the website's email switches are kept

      settings.error = 'Network down';
      await tester.tap(find.byKey(const Key('notif-comments')));
      await tester.pumpAndSettle();
      expect(tester.widget<SwitchListTile>(find.byKey(const Key('notif-comments'))).value, isTrue);
      expect(find.text('Network down'), findsOneWidget);
    });

    testWidgets('settings: delete account needs DELETE typed, then signs out', (tester) async {
      await pumpApp(tester, profile: _ready, signedIn: true);
      await openSettings(tester);

      await tester.scrollUntilVisible(find.byKey(const Key('delete-account')), 200);
      await tester.tap(find.byKey(const Key('delete-account')));
      await tester.pumpAndSettle();
      expect(tester.widget<TextButton>(find.byKey(const Key('delete-confirm'))).onPressed, isNull);

      await tester.enterText(find.byKey(const Key('delete-confirm-input')), 'DELETE');
      await tester.pump();
      await tester.tap(find.byKey(const Key('delete-confirm')));
      await tester.pumpAndSettle();

      expect(settings.calls, ['delete']);
      expect(auth.calls.last, 'signOut');
      expect(find.byKey(const Key('account-login')), findsOneWidget);
    });
  });

  group('sign up', () {
    Future<void> openSignUp(WidgetTester tester) async {
      await openLogin(tester);
      await tester.ensureVisible(find.byKey(const Key('switch-mode')));
      await tester.tap(find.byKey(const Key('switch-mode')));
      await tester.pumpAndSettle();
    }

    testWidgets('checks phone and password before creating the account', (tester) async {
      await pumpApp(tester);
      await openSignUp(tester);

      await tester.enterText(find.byKey(const Key('email')), 'new@example.com');
      await tester.enterText(find.byKey(const Key('phone')), '12345');
      await tester.enterText(find.byKey(const Key('password')), 'secret123');
      await submit(tester);
      expect(errorText(tester), contains('valid phone number'));

      await tester.enterText(find.byKey(const Key('phone')), '98765 43210');
      await tester.enterText(find.byKey(const Key('password')), 'short');
      await submit(tester);
      expect(errorText(tester), contains('at least 8 characters'));

      profiles.takenPhones.add('9876543210');
      await tester.enterText(find.byKey(const Key('password')), 'secret123');
      await submit(tester);
      expect(errorText(tester), contains('already linked'));
      expect(auth.calls, isEmpty);
    });

    testWidgets('new account: code, then agreements, then straight into the app', (tester) async {
      await pumpApp(tester);
      await openSignUp(tester);

      await tester.enterText(find.byKey(const Key('email')), 'new@example.com');
      await tester.enterText(find.byKey(const Key('phone')), '98765 43210');
      await tester.enterText(find.byKey(const Key('password')), 'secret123');
      await submit(tester);
      expect(auth.calls, ['signUp new@example.com 9876543210']);

      await tester.enterText(find.byKey(const Key('code')), '123456');
      await tester.pump();
      await tester.tap(find.byKey(const Key('verify')));
      await tester.pumpAndSettle();

      // Phone was saved with the profile, so only the agreements step remains
      expect(profiles.profile.phone, '9876543210');
      expect(find.byType(WelcomeScreen), findsOneWidget);

      // Can't continue until a role is chosen and every document is accepted
      await tester.tap(find.byKey(const Key('role-artist')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('accept-artistAgreement')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('accept-continue')));
      await tester.pumpAndSettle();
      expect(find.byType(WelcomeScreen), findsOneWidget);

      await tester.tap(find.byKey(const Key('accept-platformTerms')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('accept-continue')));
      await tester.pumpAndSettle();

      expect(profiles.profile.role, 'artist');
      expect(profiles.profile.agreementVersion, 'v2');
      expect(find.byType(WelcomeScreen), findsNothing);
      expect(find.byType(NavigationBar), findsOneWidget);
    });
  });

  group('account set-up gates', () {
    testWidgets('an account without a phone number must add one', (tester) async {
      await pumpApp(
        tester,
        profile: const Profile(clerkId: 'user_1', agreementVersion: 'v2'),
        signedIn: true,
      );
      expect(find.byType(PhoneScreen), findsOneWidget);

      profiles.updateError = 'This phone number is already linked to another account.';
      await tester.enterText(find.byKey(const Key('phone')), '9876543210');
      await tester.tap(find.byKey(const Key('save-phone')));
      await tester.pumpAndSettle();
      expect(find.textContaining('already linked'), findsOneWidget);

      profiles.updateError = null;
      await tester.tap(find.byKey(const Key('save-phone')));
      await tester.pumpAndSettle();
      expect(find.byType(PhoneScreen), findsNothing);
      expect(find.byType(NavigationBar), findsOneWidget);
    });

    testWidgets('old agreement version sends a signed-in user back to the agreements step', (tester) async {
      await pumpApp(
        tester,
        profile: const Profile(clerkId: 'user_1', agreementVersion: 'v1', phone: '9876543210'),
        signedIn: true,
      );
      expect(find.byType(WelcomeScreen), findsOneWidget);
    });
  });

  group('requireLogin', () {
    Future<bool> ask(WidgetTester tester, FakeAuthRepository repo) async {
      late bool allowed;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [authRepositoryProvider.overrideWithValue(repo)],
          child: MaterialApp(
            theme: ThemeData(extensions: const [OrtistsColors.dark]),
            home: Consumer(
              builder: (context, ref, _) => Scaffold(
                body: TextButton(
                  onPressed: () => allowed = requireLogin(context, ref, action: 'like this'),
                  child: const Text('like'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('like'));
      await tester.pumpAndSettle();
      return allowed;
    }

    testWidgets('guests get the join sheet and the action is blocked', (tester) async {
      expect(await ask(tester, FakeAuthRepository()), isFalse);
      expect(find.text('Log in or create a free account to like this.'), findsOneWidget);
    });

    testWidgets('signed-in users pass straight through', (tester) async {
      expect(await ask(tester, FakeAuthRepository(user: testUser)), isTrue);
      expect(find.text('Join Ortists'), findsNothing);
    });
  });
}
