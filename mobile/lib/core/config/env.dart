/// Build-time configuration, passed with `--dart-define` (see README).
///
///   flutter run  --dart-define=API_BASE_URL=http://192.168.1.10:3000
///   flutter build appbundle --dart-define=API_BASE_URL=https://ortist.art
///
/// Only public values belong here — never secrets.
abstract final class Env {
  /// Where the Next.js app runs. Defaults to the Android emulator's alias for
  /// the host machine's localhost, so `npm run dev` + emulator works out of the box.
  static const apiBaseUrl = String.fromEnvironment('API_BASE_URL', defaultValue: 'http://10.0.2.2:3000');

  /// Clerk publishable key (pk_test_… / pk_live_…). Public by design.
  static const clerkPublishableKey = String.fromEnvironment('CLERK_PUBLISHABLE_KEY');

  /// Google OAuth **Web** client ID (the one in Clerk's Google custom credentials).
  /// Android's Google sign-in issues an ID token for it, which Clerk accepts. Public by design.
  static const googleWebClientId = String.fromEnvironment('GOOGLE_WEB_CLIENT_ID');

  /// The public website. Shared links always point here (never at a dev server),
  /// so they open for anyone: `https://ortist.art/feed/{id}`, `/u/{username}`.
  /// Override with `--dart-define=SITE_URL=…` while ortist.art is not live (test builds).
  static const siteUrl = String.fromEnvironment('SITE_URL', defaultValue: 'https://ortist.art');

  static bool get isProd => apiBaseUrl.startsWith('https://ortist.art');
}
