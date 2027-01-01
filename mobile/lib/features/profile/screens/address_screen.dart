import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../core/api/api_exception.dart';
import '../../../core/auth/session.dart';
import '../../../core/theme/skeleton.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/theme/widgets.dart';
import '../../feed/providers/feed_providers.dart';
import '../providers/profile_providers.dart';
import '../widgets/address_form.dart';

/// Full-screen page to add or edit my address (pickup for sold artwork and
/// delivery for my own orders). Pops with the saved `Address`.
class AddressScreen extends ConsumerWidget {
  const AddressScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final signedIn = ref.watch(viewerIdProvider) != null;
    final address = ref.watch(myAddressProvider);
    final myName = ref.watch(sessionProvider).value?.profile?.displayName ?? '';

    Widget centered(List<Widget> children) => Center(
      child: Padding(
        padding: const EdgeInsets.all(Insets.xl),
        child: Column(mainAxisSize: MainAxisSize.min, children: children),
      ),
    );

    return Scaffold(
      appBar: AppBar(title: Text(address.value == null ? 'Add address' : 'Edit address')),
      body: !signedIn
          ? centered([
              Text(
                'Log in to add your address.',
                textAlign: TextAlign.center,
                style: TextStyle(color: c.text3),
              ),
              const SizedBox(height: Insets.lg),
              PrimaryButton(label: 'Log in', onPressed: () => context.push(Routes.login)),
            ])
          : address.when(
              skipLoadingOnReload: true,
              loading: () => const FormSkeleton(fields: 6),
              error: (e, _) => centered([
                Text(
                  e is ApiException ? e.message : 'Could not load your address.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: c.text3),
                ),
                const SizedBox(height: Insets.lg),
                SecondaryButton(label: 'Try again', onPressed: () => ref.invalidate(myAddressProvider)),
              ]),
              data: (a) => SafeArea(
                child: SingleChildScrollView(
                  keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.all(Insets.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'The courier collects sold artworks from this address, and your own orders are delivered here.',
                        style: TextStyle(color: c.text4, fontSize: 13, height: 1.4),
                      ),
                      const SizedBox(height: Insets.lg),
                      AddressForm(
                        key: ValueKey(a?.id ?? 'new'),
                        initial: a,
                        defaultName: myName,
                        onSaved: (saved) => Navigator.of(context).pop(saved),
                        onCancel: () => Navigator.of(context).maybePop(),
                      ),
                      const SizedBox(height: Insets.lg),
                      Row(
                        children: [
                          Icon(Icons.lock_outline_rounded, size: 12, color: c.text5),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'Only you and the courier can see this address.',
                              style: TextStyle(color: c.text5, fontSize: 11),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}
