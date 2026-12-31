import 'auth_user.dart';

/// Login, behind our own interface so the provider (Clerk's beta Flutter SDK
/// today) can be swapped without touching screens.
abstract interface class AuthRepository {
  /// Null for guests.
  AuthUser? get currentUser;

  /// Emits whenever the signed-in user changes (sign in, sign out, profile edit).
  Stream<AuthUser?> get userChanges;

  /// Restores a saved session. Safe to call more than once.
  Future<void> init();

  /// Starts sign-up and emails a 6-digit code. Finish with [verifyEmailCode].
  Future<void> signUp({required String email, required String password, required String phone});

  /// Completes sign-up with the emailed code; the user is signed in afterwards.
  Future<void> verifyEmailCode(String code);

  /// Signs in. Returns [SignInResult.needsEmailCode] when the login service
  /// wants a code it just emailed (new device); finish with [verifySignInCode].
  Future<SignInResult> signIn({required String email, required String password});

  /// Password-free sign-in: emails a 6-digit code to an existing account
  /// (also works for accounts made with Google on the website, which have no
  /// password). Finish with [verifySignInCode].
  Future<void> sendSignInCode(String email);

  Future<void> verifySignInCode(String code);

  /// Forgot password, step 1: emails a 6-digit reset code. Finish with [resetPassword].
  Future<void> sendPasswordResetCode(String email);

  /// Forgot password, step 2: sets the new password; the user is signed in afterwards.
  Future<void> resetPassword({required String code, required String newPassword});

  /// "Continue with Google": Android's account picker, then the login service.
  /// Logs in, or creates the account the first time (same as the website).
  /// Returns false when the user closed the picker.
  Future<bool> signInWithGoogle();

  /// A fresh session token for `Authorization: Bearer …`, or null for guests.
  Future<String?> sessionToken();

  Future<void> signOut();

  void dispose();
}

enum SignInResult { signedIn, needsEmailCode }

/// A login failure with a message that can be shown to the user as-is.
class AuthException implements Exception {
  const AuthException(this.message);
  final String message;

  @override
  String toString() => 'AuthException: $message';
}
