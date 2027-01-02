import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../core/api/api_exception.dart';
import '../../../core/auth/auth_repository.dart';
import '../../../core/auth/session.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/theme/widgets.dart';
import '../../../core/utils/phone.dart';
import '../../../data/repositories/profile_repository.dart';

enum _Mode { signIn, signUp }

/// [codeEmail]: its own page that asks only for the email for an emailed-code login.
enum _Step { form, codeEmail, signUpCode, signInCode, resetEmail, resetCode }

/// Log in / create account with email + password (+ phone on sign-up),
/// then the emailed code. Same fields and rules as the website's sign-up form.
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key, this.startWithSignUp = false});

  final bool startWithSignUp;

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  late _Mode _mode = widget.startWithSignUp ? _Mode.signUp : _Mode.signIn;
  _Step _step = _Step.form;
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _password = TextEditingController();
  final _code = TextEditingController();

  /// Email typed on the emailed-code page (kept apart from the password form).
  final _codeEmail = TextEditingController();

  /// Forgot password: its own email field, then the code + new password.
  final _resetEmail = TextEditingController();
  final _newPassword = TextEditingController();
  bool _showPassword = false;
  bool _busy = false;

  /// The code step was reached without a password (emailed-code login).
  bool _codeLogin = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _phone.dispose();
    _password.dispose();
    _code.dispose();
    _codeEmail.dispose();
    _resetEmail.dispose();
    _newPassword.dispose();
    super.dispose();
  }

  AuthRepository get _auth => ref.read(authRepositoryProvider);

  /// Runs [action], showing its error message if it fails.
  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } on AuthException catch (e) {
      _error = e.message;
    } on ApiException catch (e) {
      _error = e.message;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _fail(String message) => setState(() => _error = message);

  Future<void> _submitForm() async {
    final email = _email.text.trim();
    final password = _password.text;
    if (!email.contains('@')) return _fail('Enter your email address.');

    if (_mode == _Mode.signIn) {
      if (password.isEmpty) return _fail('Enter your password.');
      return _run(() async {
        final result = await _auth.signIn(email: email, password: password);
        if (result == SignInResult.needsEmailCode) {
          if (mounted) setState(() => _step = _Step.signInCode);
        } else {
          _finish();
        }
      });
    }

    final phone = normalizePhone(_phone.text);
    if (!phone.valid) return _fail('Enter a valid phone number (10–15 digits).');
    if (password.length < 8) return _fail('Password must be at least 8 characters.');
    return _run(() async {
      // Phone numbers are unique per account — check before creating the user
      final free = await ref.read(profileRepositoryProvider).phoneAvailable(phone.phone);
      if (!free) throw const AuthException('This phone number is already linked to another account.');
      await _auth.signUp(email: email, password: password, phone: phone.phone);
      if (mounted) setState(() => _step = _Step.signUpCode);
    });
  }

  /// Password-free login: email a code (works for accounts made with Google on the website).
  Future<void> _sendCode() async {
    final email = _codeEmail.text.trim();
    if (!email.contains('@')) return _fail('Enter your email address.');
    return _run(() async {
      await _auth.sendSignInCode(email);
      if (_auth.currentUser != null) return _finish();
      if (mounted) {
        setState(() {
          _codeLogin = true;
          _step = _Step.signInCode;
        });
      }
    });
  }

  /// Forgot password, step 1: email a reset code.
  Future<void> _sendResetCode() async {
    final email = _resetEmail.text.trim();
    if (!email.contains('@')) return _fail('Enter your email address.');
    return _run(() async {
      await _auth.sendPasswordResetCode(email);
      if (mounted) {
        setState(() {
          _code.clear();
          _newPassword.clear();
          _step = _Step.resetCode;
        });
      }
    });
  }

  /// Forgot password, step 2: code + new password, then signed in.
  Future<void> _submitReset() async {
    final code = _code.text.trim();
    final password = _newPassword.text;
    if (code.length < 6) return _fail('Enter the 6-digit code from the email.');
    if (password.length < 8) return _fail('Password must be at least 8 characters.');
    return _run(() async {
      await _auth.resetPassword(code: code, newPassword: password);
      _finish();
    });
  }

  Future<void> _submitCode() => _run(() async {
    final code = _code.text.trim();
    if (_step == _Step.signUpCode) {
      await _auth.verifyEmailCode(code);
      // Save the phone on the new profile straight away, so the phone step is skipped.
      final user = _auth.currentUser;
      if (user != null) {
        await ref.read(profileRepositoryProvider).sync(user, phone: normalizePhone(_phone.text).phone);
      }
    } else {
      await _auth.verifySignInCode(code);
    }
    _finish();
  });

  /// Google's account picker, then the login service. Closing the picker is not an error.
  Future<void> _google() => _run(() async {
    if (await _auth.signInWithGoogle()) _finish();
  });

  /// Signed in: go back to where the user was. Unfinished account steps
  /// (agreements, phone) are handled by the router.
  void _finish() {
    if (!mounted) return;
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(Routes.feed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(Insets.xl),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ...switch (_step) {
                    _Step.form => _form(c),
                    _Step.codeEmail => _codeEmailStep(c),
                    _Step.signUpCode || _Step.signInCode => _codeStep(c),
                    _Step.resetEmail => _resetEmailStep(c),
                    _Step.resetCode => _resetCodeStep(c),
                  },
                  if (_error != null) ...[
                    const SizedBox(height: Insets.md),
                    Text(
                      _error!,
                      key: const Key('auth-error'),
                      style: TextStyle(color: c.danger, fontSize: 13),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _form(OrtistsColors c) {
    final signUp = _mode == _Mode.signUp;
    return [
      Text(
        signUp ? 'Create your account' : 'Welcome back',
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600),
      ),
      const SizedBox(height: Insets.xs),
      Text(
        signUp ? 'Fill in the details to get started.' : 'Log in to like, follow, post and buy.',
        textAlign: TextAlign.center,
        style: TextStyle(color: c.text4, fontSize: 14),
      ),
      const SizedBox(height: Insets.xl),
      OutlinedButton(
        key: const Key('google'),
        onPressed: _busy ? null : _google,
        style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const _GoogleMark(),
            const SizedBox(width: Insets.sm),
            Text(signUp ? 'Sign up with Google' : 'Continue with Google'),
          ],
        ),
      ),
      const SizedBox(height: Insets.lg),
      Row(
        children: [
          Expanded(child: Divider(color: c.border)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Insets.md),
            child: Text('or use your email', style: TextStyle(color: c.text5, fontSize: 13)),
          ),
          Expanded(child: Divider(color: c.border)),
        ],
      ),
      const SizedBox(height: Insets.lg),
      TextField(
        key: const Key('email'),
        controller: _email,
        keyboardType: TextInputType.emailAddress,
        autofillHints: const [AutofillHints.email],
        textInputAction: TextInputAction.next,
        decoration: const InputDecoration(labelText: 'Email address'),
      ),
      if (signUp) ...[
        const SizedBox(height: Insets.md),
        TextField(
          key: const Key('phone'),
          controller: _phone,
          keyboardType: TextInputType.phone,
          autofillHints: const [AutofillHints.telephoneNumber],
          textInputAction: TextInputAction.next,
          decoration: const InputDecoration(labelText: 'Phone number', hintText: '+91 98765 43210'),
        ),
      ],
      const SizedBox(height: Insets.md),
      TextField(
        key: const Key('password'),
        controller: _password,
        obscureText: !_showPassword,
        autofillHints: [signUp ? AutofillHints.newPassword : AutofillHints.password],
        onSubmitted: (_) => _submitForm(),
        decoration: InputDecoration(
          labelText: 'Password',
          suffixIcon: IconButton(
            tooltip: _showPassword ? 'Hide password' : 'Show password',
            icon: Icon(_showPassword ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 20),
            onPressed: () => setState(() => _showPassword = !_showPassword),
          ),
        ),
      ),
      if (!signUp)
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            key: const Key('forgot-password'),
            onPressed: _busy
                ? null
                : () => setState(() {
                    _step = _Step.resetEmail;
                    _resetEmail.clear();
                    _error = null;
                  }),
            child: const Text('Forgot password?'),
          ),
        )
      else
        const SizedBox(height: Insets.md),
      const SizedBox(height: Insets.md),
      PrimaryButton(
        key: const Key('submit'),
        label: signUp ? 'Continue' : 'Log in',
        loading: _busy,
        expand: true,
        onPressed: _submitForm,
      ),
      if (!signUp) ...[
        const SizedBox(height: Insets.lg),
        Row(
          children: [
            Expanded(child: Divider(color: c.border)),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Insets.md),
              child: Text('or', style: TextStyle(color: c.text5, fontSize: 13)),
            ),
            Expanded(child: Divider(color: c.border)),
          ],
        ),
        const SizedBox(height: Insets.lg),
        OutlinedButton.icon(
          key: const Key('email-code'),
          // Opens its own page; nothing typed on this page is used
          onPressed: _busy
              ? null
              : () => setState(() {
                  _step = _Step.codeEmail;
                  _codeEmail.clear();
                  _error = null;
                }),
          icon: const Icon(Icons.mail_outline, size: 18),
          label: const Text('Log in with an email code'),
          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
        ),
      ],
      const SizedBox(height: Insets.md),
      TextButton(
        key: const Key('switch-mode'),
        onPressed: _busy
            ? null
            : () => setState(() {
                _mode = signUp ? _Mode.signIn : _Mode.signUp;
                _error = null;
              }),
        child: Text(signUp ? 'Already have an account? Log in' : 'New here? Create an account'),
      ),
    ];
  }

  /// Emailed-code login, page 1: just the email.
  List<Widget> _codeEmailStep(OrtistsColors c) => [
    const Text(
      'Log in with an email code',
      textAlign: TextAlign.center,
      style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600),
    ),
    const SizedBox(height: Insets.xs),
    Text(
      'No password needed. Enter the email of your Ortists account (also if you signed up with Google) and we’ll send you a 6-digit code.',
      textAlign: TextAlign.center,
      style: TextStyle(color: c.text4, fontSize: 14),
    ),
    const SizedBox(height: Insets.xl),
    TextField(
      key: const Key('code-email'),
      controller: _codeEmail,
      autofocus: true,
      keyboardType: TextInputType.emailAddress,
      autofillHints: const [AutofillHints.email],
      textInputAction: TextInputAction.send,
      onSubmitted: (_) => _sendCode(),
      decoration: const InputDecoration(labelText: 'Email address'),
    ),
    const SizedBox(height: Insets.xl),
    PrimaryButton(key: const Key('send-code'), label: 'Send code', loading: _busy, expand: true, onPressed: _sendCode),
    const SizedBox(height: Insets.md),
    TextButton(
      key: const Key('back-to-password'),
      onPressed: _busy
          ? null
          : () => setState(() {
              _step = _Step.form;
              _error = null;
            }),
      child: const Text('Log in with a password instead'),
    ),
  ];

  /// Forgot password, page 1: just the email.
  List<Widget> _resetEmailStep(OrtistsColors c) => [
    const Text(
      'Reset your password',
      textAlign: TextAlign.center,
      style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600),
    ),
    const SizedBox(height: Insets.xs),
    Text(
      'Enter the email of your Ortists account and we’ll send you a code to set a new password.',
      textAlign: TextAlign.center,
      style: TextStyle(color: c.text4, fontSize: 14),
    ),
    const SizedBox(height: Insets.xl),
    TextField(
      key: const Key('reset-email'),
      controller: _resetEmail,
      autofocus: true,
      keyboardType: TextInputType.emailAddress,
      autofillHints: const [AutofillHints.email],
      textInputAction: TextInputAction.send,
      onSubmitted: (_) => _sendResetCode(),
      decoration: const InputDecoration(labelText: 'Email address'),
    ),
    const SizedBox(height: Insets.xl),
    PrimaryButton(
      key: const Key('send-reset'),
      label: 'Send reset code',
      loading: _busy,
      expand: true,
      onPressed: _sendResetCode,
    ),
    const SizedBox(height: Insets.md),
    TextButton(
      onPressed: _busy
          ? null
          : () => setState(() {
              _step = _Step.form;
              _error = null;
            }),
      child: const Text('Back to log in'),
    ),
  ];

  /// Forgot password, page 2: code + new password.
  List<Widget> _resetCodeStep(OrtistsColors c) => [
    const Text(
      'Set a new password',
      textAlign: TextAlign.center,
      style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600),
    ),
    const SizedBox(height: Insets.xs),
    Text(
      'We sent a 6-digit code to ${_resetEmail.text.trim()}',
      textAlign: TextAlign.center,
      style: TextStyle(color: c.text4, fontSize: 14),
    ),
    const SizedBox(height: Insets.xl),
    TextField(
      key: const Key('reset-code'),
      controller: _code,
      autofocus: true,
      keyboardType: TextInputType.number,
      autofillHints: const [AutofillHints.oneTimeCode],
      textAlign: TextAlign.center,
      maxLength: 6,
      style: const TextStyle(fontSize: 20, letterSpacing: 8),
      textInputAction: TextInputAction.next,
      decoration: const InputDecoration(hintText: '······', counterText: ''),
    ),
    const SizedBox(height: Insets.md),
    TextField(
      key: const Key('new-password'),
      controller: _newPassword,
      obscureText: !_showPassword,
      autofillHints: const [AutofillHints.newPassword],
      onSubmitted: (_) => _submitReset(),
      decoration: InputDecoration(
        labelText: 'New password (at least 8 characters)',
        suffixIcon: IconButton(
          tooltip: _showPassword ? 'Hide password' : 'Show password',
          icon: Icon(_showPassword ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 20),
          onPressed: () => setState(() => _showPassword = !_showPassword),
        ),
      ),
    ),
    const SizedBox(height: Insets.xl),
    PrimaryButton(
      key: const Key('save-password'),
      label: 'Save password & log in',
      loading: _busy,
      expand: true,
      onPressed: _submitReset,
    ),
    const SizedBox(height: Insets.md),
    TextButton(onPressed: _busy ? null : _sendResetCode, child: const Text('Send a new code')),
    TextButton(
      onPressed: _busy
          ? null
          : () => setState(() {
              _step = _Step.resetEmail;
              _error = null;
            }),
      child: const Text('Use a different email'),
    ),
  ];

  List<Widget> _codeStep(OrtistsColors c) => [
    const Text(
      'Check your email',
      textAlign: TextAlign.center,
      style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600),
    ),
    const SizedBox(height: Insets.xs),
    Text(
      'We sent a 6-digit code to ${(_codeLogin ? _codeEmail : _email).text.trim()}',
      textAlign: TextAlign.center,
      style: TextStyle(color: c.text4, fontSize: 14),
    ),
    const SizedBox(height: Insets.xl),
    TextField(
      key: const Key('code'),
      controller: _code,
      autofocus: true,
      keyboardType: TextInputType.number,
      autofillHints: const [AutofillHints.oneTimeCode],
      textAlign: TextAlign.center,
      maxLength: 6,
      style: const TextStyle(fontSize: 20, letterSpacing: 8),
      onChanged: (_) => setState(() {}),
      onSubmitted: (_) => _submitCode(),
      decoration: const InputDecoration(hintText: '······', counterText: ''),
    ),
    const SizedBox(height: Insets.lg),
    PrimaryButton(
      key: const Key('verify'),
      label: 'Verify & continue',
      loading: _busy,
      expand: true,
      onPressed: _code.text.trim().length < 6 ? null : _submitCode,
    ),
    const SizedBox(height: Insets.md),
    if (_codeLogin)
      TextButton(
        key: const Key('resend-code'),
        onPressed: _busy ? null : _sendCode,
        child: const Text('Send a new code'),
      ),
    TextButton(
      onPressed: _busy
          ? null
          : () => setState(() {
              // Back to the page where this email was typed
              _step = _codeLogin ? _Step.codeEmail : _Step.form;
              _code.clear();
              _error = null;
            }),
      child: const Text('Use a different email'),
    ),
  ];
}

/// Google's multi-colour "G", drawn so no image asset is needed.
class _GoogleMark extends StatelessWidget {
  const _GoogleMark();

  @override
  Widget build(BuildContext context) =>
      const SizedBox.square(dimension: 18, child: CustomPaint(painter: _GooglePainter()));
}

class _GooglePainter extends CustomPainter {
  const _GooglePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final stroke = s * 0.2;
    final rect = Rect.fromLTWH(stroke / 2, stroke / 2, s - stroke, s - stroke);
    Paint arc(Color color) => Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    const deg = 3.14159265 / 180;
    canvas
      ..drawArc(rect, -40 * deg, -100 * deg, false, arc(const Color(0xFFEA4335))) // red, top
      ..drawArc(rect, -140 * deg, -90 * deg, false, arc(const Color(0xFFFBBC05))) // yellow, left
      ..drawArc(rect, -230 * deg, -95 * deg, false, arc(const Color(0xFF34A853))) // green, bottom
      ..drawArc(rect, 35 * deg, -35 * deg, false, arc(const Color(0xFF4285F4))) // blue, right
      ..drawRect(
        Rect.fromLTWH(s / 2, s / 2 - stroke / 2, s / 2 - stroke / 4, stroke),
        Paint()..color = const Color(0xFF4285F4),
      );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
