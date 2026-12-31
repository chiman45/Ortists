import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/auth/session.dart';
import '../../../core/theme/tokens.dart';
import '../../../data/repositories/settings_repository.dart';
import '../../gallery/screens/orders_screen.dart';
import 'address_screen.dart';

/// The signed-in user's notification switches, loaded from `/api/settings`.
final notificationPrefsProvider = FutureProvider.autoDispose<Map<String, bool>>(
  (ref) => ref.watch(settingsRepositoryProvider).notificationPrefs(),
);

/// Settings: account, notification switches, log out, delete account.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  /// Local copy while editing; null until loaded.
  Map<String, bool>? _prefs;
  bool _busy = false;

  static const _switches = [
    (NotifPref.likes, 'Likes', 'When someone likes your artwork'),
    (NotifPref.comments, 'Comments', 'When someone comments on your artwork'),
    (NotifPref.follows, 'New followers', 'When someone follows you'),
    (NotifPref.messages, 'Messages', 'When you get a new message'),
    (NotifPref.projectUpdates, 'Project updates', 'Changes on your hire requests'),
  ];

  void _snack(String text) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _toggle(String key, bool on) async {
    final before = _prefs!;
    final next = {...before, key: on};
    setState(() => _prefs = next);
    try {
      await ref.read(settingsRepositoryProvider).saveNotificationPrefs(next);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _prefs = before);
      _snack(e.message);
    }
  }

  void _push(Widget page) =>
      Navigator.of(context, rootNavigator: true).push(MaterialPageRoute<void>(builder: (_) => page));

  Future<void> _logout() async {
    final c = context.colors;
    final sure = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Log out?'),
        content: const Text('You can log back in at any time.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
          TextButton(
            key: const Key('settings-logout-confirm'),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text('Log out', style: TextStyle(color: c.danger)),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    try {
      await ref.read(authRepositoryProvider).signOut();
      if (mounted) Navigator.of(context).pop();
    } on Exception {
      if (mounted) _snack('Could not log out. Please try again.');
    }
  }

  Future<void> _deleteAccount() async {
    final sure = await showDialog<bool>(context: context, builder: (_) => const _DeleteDialog());
    if (sure != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await ref.read(settingsRepositoryProvider).deleteAccount();
      // The login no longer exists on the server; clear it here too
      try {
        await ref.read(authRepositoryProvider).signOut();
      } on Exception {
        // Already invalid — nothing more to do
      }
      if (!mounted) return;
      Navigator.of(context).pop();
      _snack('Your account has been deleted.');
    } on ApiException catch (e) {
      if (mounted) _snack(e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final email = ref.watch(sessionProvider).value?.user?.email;
    final loaded = ref.watch(notificationPrefsProvider);
    if (_prefs == null && loaded.hasValue) _prefs = loaded.value;

    Widget header(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(Insets.lg, Insets.xl, Insets.lg, Insets.sm),
      child: Semantics(
        header: true,
        child: Text(
          text.toUpperCase(),
          style: TextStyle(color: c.text4, fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 0.8),
        ),
      ),
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: AbsorbPointer(
        absorbing: _busy,
        child: ListView(
          children: [
            header('Account'),
            ListTile(
              leading: const Icon(Icons.mail_outline_rounded),
              title: const Text('Email'),
              subtitle: Text(email ?? '—'),
            ),
            ListTile(
              key: const Key('settings-orders'),
              leading: const Icon(Icons.receipt_long_outlined),
              title: const Text('My orders'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => _push(const OrdersScreen()),
            ),
            ListTile(
              key: const Key('settings-address'),
              leading: const Icon(Icons.place_outlined),
              title: const Text('My address'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => _push(const AddressScreen()),
            ),

            header('Notifications'),
            if (_prefs != null)
              for (final (key, title, desc) in _switches)
                SwitchListTile(
                  key: Key('notif-$key'),
                  title: Text(title),
                  subtitle: Text(desc, style: TextStyle(color: c.text4, fontSize: 13)),
                  value: _prefs![key] ?? true,
                  onChanged: (v) => _toggle(key, v),
                )
            else if (loaded.hasError)
              ListTile(
                title: const Text("Couldn't load your notification settings."),
                trailing: TextButton(
                  onPressed: () => ref.invalidate(notificationPrefsProvider),
                  child: const Text('Retry'),
                ),
              )
            else
              const Padding(
                padding: EdgeInsets.all(Insets.lg),
                child: Center(child: CircularProgressIndicator()),
              ),

            header('Session'),
            ListTile(
              key: const Key('settings-logout'),
              leading: Icon(Icons.logout_rounded, color: c.danger),
              title: Text('Log out', style: TextStyle(color: c.danger)),
              onTap: _logout,
            ),
            ListTile(
              key: const Key('delete-account'),
              leading: Icon(Icons.delete_forever_outlined, color: c.danger),
              title: Text('Delete account', style: TextStyle(color: c.danger)),
              subtitle: Text(
                'Removes your profile, posts, comments and likes for good',
                style: TextStyle(color: c.text4, fontSize: 13),
              ),
              trailing: _busy
                  ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : null,
              onTap: _deleteAccount,
            ),
            const SizedBox(height: Insets.xxl),
          ],
        ),
      ),
    );
  }
}

/// "Type DELETE to confirm" — same safeguard as the website.
class _DeleteDialog extends StatefulWidget {
  const _DeleteDialog();

  @override
  State<_DeleteDialog> createState() => _DeleteDialogState();
}

class _DeleteDialogState extends State<_DeleteDialog> {
  final _input = TextEditingController();

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final ok = _input.text.trim() == 'DELETE';
    return AlertDialog(
      title: const Text('Delete your account?'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Your profile, artworks, comments, likes, saved posts and addresses will be removed. '
            'This cannot be undone.',
          ),
          const SizedBox(height: Insets.lg),
          TextField(
            key: const Key('delete-confirm-input'),
            controller: _input,
            autofocus: true,
            textCapitalization: TextCapitalization.characters,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(hintText: 'Type DELETE to confirm'),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Cancel')),
        TextButton(
          key: const Key('delete-confirm'),
          onPressed: ok ? () => Navigator.of(context).pop(true) : null,
          child: Text('Delete forever', style: TextStyle(color: ok ? c.danger : c.text5)),
        ),
      ],
    );
  }
}
