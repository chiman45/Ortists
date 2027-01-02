import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/auth/session.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/theme/widgets.dart';
import '../../../data/models/profile.dart';
import '../../../data/repositories/profile_repository.dart';
import '../../feed/widgets/post_card.dart';
import '../data/canvas_sizes.dart';
import '../widgets/response_time_picker.dart';
import '../data/profile_api.dart';
import '../providers/profile_providers.dart';
import 'address_screen.dart';

enum _Section {
  basic('Basic Info'),
  availability('Availability'),
  pricing('Pricing');

  const _Section(this.label);
  final String label;
}

/// Edit my profile: the same fields the website's Edit Profile saves with
/// `PATCH /api/profile/sync` — name, username, bio, location, picture,
/// availability, response time, tag and a price per canvas size.
class EditProfileScreen extends ConsumerStatefulWidget {
  const EditProfileScreen({super.key});

  @override
  ConsumerState<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends ConsumerState<EditProfileScreen> {
  static const _bioMax = 400;

  final _name = TextEditingController();
  final _username = TextEditingController();
  final _bio = TextEditingController();
  final _location = TextEditingController();
  final _responseTime = TextEditingController();
  final _tag = TextEditingController();

  _Section _section = _Section.basic;
  Profile? _profile;
  String _originalUsername = '';
  bool _available = true;

  /// Null until loaded. When loading failed they are left out of the save,
  /// so existing prices are never wiped.
  Map<String, int>? _prices;
  String? _pricesError;
  String _category = canvasCategories.first.id;

  String? _newAvatarUrl; // uploaded, saved with the rest of the form
  String? _newBannerUrl;
  bool _uploading = false; // avatar
  bool _uploadingBanner = false;

  bool get _busyUploading => _uploading || _uploadingBanner;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final session = ref.read(sessionProvider).value;
    final p = _profile = session?.profile;
    if (p == null) return;
    _name.text = p.displayName ?? session?.user?.name ?? '';
    _originalUsername = p.username ?? '';
    _username.text = _originalUsername;
    _bio.text = p.bio ?? '';
    _location.text = p.location ?? '';
    // Picked from Hours / Days now; older free text is read as the nearest value
    final rt = parseResponseTime(p.responseTime);
    _responseTime.text = formatResponseTime(rt.n, rt.unit);
    _tag.text = p.tag ?? 'Artist';
    _available = p.available;
    _loadPrices();
  }

  @override
  void dispose() {
    for (final c in [_name, _username, _bio, _location, _responseTime, _tag]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _loadPrices() async {
    final id = _profile?.clerkId;
    if (id == null) return;
    setState(() => _pricesError = null);
    try {
      final prices = await ref.read(profileApiProvider).sizePrices(id);
      if (mounted) setState(() => _prices = prices ?? {});
    } on ApiException catch (e) {
      if (mounted) setState(() => _pricesError = e.message);
    }
  }

  Future<void> _changeAvatar() => _pickAndUpload(banner: false);

  Future<void> _changeBanner() => _pickAndUpload(banner: true);

  /// Picks a photo, re-encodes it and uploads it. Saved with the rest of the form.
  Future<void> _pickAndUpload({required bool banner}) async {
    if (_busyUploading || _saving) return;
    final XFile? picked;
    try {
      // Fits the photo inside 2560 × 2560 without changing its shape
      picked = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 2560, maxHeight: 2560);
    } on PlatformException catch (e) {
      if (mounted) setState(() => _error = e.message ?? 'Could not open your photos.');
      return;
    }
    if (picked == null || !mounted) return;

    void busy(bool on) => banner ? _uploadingBanner = on : _uploading = on;
    setState(() {
      busy(true);
      _error = null;
    });
    try {
      // Re-encode as JPEG (quality 88), like the website does before uploading
      Uint8List? bytes;
      try {
        bytes = await FlutterImageCompress.compressWithFile(
          picked.path,
          minWidth: 2560,
          minHeight: 2560,
          quality: 88,
          format: CompressFormat.jpeg,
        );
      } on Object {
        bytes = null; // a format the compressor can't read: send it untouched
      }
      final compressed = bytes != null && bytes.isNotEmpty;
      final Uint8List data = bytes != null && bytes.isNotEmpty ? bytes : await picked.readAsBytes();
      final ext = picked.name.contains('.') ? picked.name.split('.').last.toLowerCase() : 'jpg';
      final url = await ref
          .read(profileApiProvider)
          .uploadImage(
            data,
            bucket: 'avatars',
            name: '${banner ? 'banner' : 'avatar'}.${compressed ? 'jpg' : ext}',
            contentType: compressed ? 'image/jpeg' : (picked.mimeType ?? _mimeFor(ext)),
          );
      if (mounted) setState(() => banner ? _newBannerUrl = url : _newAvatarUrl = url);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => busy(false));
    }
  }

  static String _mimeFor(String ext) => switch (ext) {
    'png' => 'image/png',
    'webp' => 'image/webp',
    'gif' => 'image/gif',
    'heic' || 'heif' => 'image/heic',
    _ => 'image/jpeg',
  };

  void _fail(String message, _Section section) => setState(() {
    _error = message;
    _section = section;
  });

  Future<void> _save() async {
    if (_saving || _busyUploading) return;
    final name = _name.text.trim();
    final username = _username.text.trim().replaceFirst(RegExp(r'^@+'), '');
    final bio = _bio.text.trim();
    final location = _location.text.trim();
    final responseTime = _responseTime.text.trim();
    final tag = _tag.text.trim();
    final usernameChanged = _username.text != _originalUsername;

    if (name.isEmpty) return _fail('Enter your display name.', _Section.basic);
    if (usernameChanged && !RegExp(r'^[A-Za-z0-9._-]{3,30}$').hasMatch(username)) {
      return _fail(
        'Usernames are 3–30 characters: letters, numbers, dots, dashes and underscores.',
        _Section.basic,
      );
    }
    if (bio.length > _bioMax) return _fail('Keep your bio under $_bioMax characters.', _Section.basic);

    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(profileRepositoryProvider).update({
        'display_name': name,
        if (usernameChanged) 'username': username,
        'bio': bio.isEmpty ? null : bio,
        'location': location.isEmpty ? null : location,
        'tag': tag.isEmpty ? 'Artist' : tag,
        'available': _available,
        'response_time': responseTime.isEmpty ? 'Within 24 hours' : responseTime,
        // Custom sizes left without a price are dropped
        'size_prices': ?_prices == null ? null : {
          for (final e in _prices!.entries)
            if (e.value > 0) e.key: e.value,
        },
        'avatar_url': ?_newAvatarUrl,
        'banner_url': ?_newBannerUrl,
      });
      ref.invalidate(profileByHandleProvider);
      await ref.read(sessionProvider.notifier).refresh();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Profile saved')));
      Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final profile = _profile;
    if (profile == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Edit profile')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(Insets.xl),
            child: Text(
              'Log in to edit your profile.',
              textAlign: TextAlign.center,
              style: TextStyle(color: c.text3),
            ),
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Edit profile')),
      body: SafeArea(
        child: Column(
          children: [
            SizedBox(
              height: 52,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: Insets.lg, vertical: 4),
                itemCount: _Section.values.length,
                separatorBuilder: (_, _) => const SizedBox(width: Insets.sm),
                itemBuilder: (_, i) {
                  final s = _Section.values[i];
                  return _Pill(
                    key: Key('edit-section-${s.name}'),
                    label: s.label,
                    selected: _section == s,
                    onTap: () => setState(() => _section = s),
                  );
                },
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.all(Insets.lg),
                child: switch (_section) {
                  _Section.basic => _basic(profile),
                  _Section.availability => _availability(),
                  _Section.pricing => _pricing(),
                },
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(Insets.lg, Insets.md, Insets.lg, Insets.md),
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: c.border)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: Insets.sm),
                      child: Semantics(
                        liveRegion: true,
                        child: Text(
                          _error!,
                          key: const Key('edit-profile-error'),
                          style: TextStyle(color: c.danger, fontSize: 13),
                        ),
                      ),
                    ),
                  PrimaryButton(
                    key: const Key('edit-profile-save'),
                    label: _saving ? 'Saving…' : 'Save changes',
                    loading: _saving,
                    expand: true,
                    onPressed: _busyUploading ? null : _save,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _label(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(
      text,
      style: TextStyle(color: context.colors.text4, fontSize: 12, fontWeight: FontWeight.w600),
    ),
  );

  /// The wide image at the top of the profile (3 : 1, like the website).
  Widget _bannerPicker(Profile profile) {
    final c = context.colors;
    final url = _newBannerUrl ?? profile.bannerUrl;
    final has = url != null && url.isNotEmpty;
    final fg = has ? Colors.white : c.text3;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _label('Banner'),
        Semantics(
          button: true,
          label: has ? 'Change banner' : 'Upload banner',
          excludeSemantics: true,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(Radii.card),
            child: Material(
              color: c.subtle,
              child: InkWell(
                key: const Key('edit-banner'),
                onTap: _busyUploading || _saving ? null : _changeBanner,
                child: AspectRatio(
                  aspectRatio: 3,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (has) CachedNetworkImage(imageUrl: url, fit: BoxFit.cover),
                      if (has) ColoredBox(color: Colors.black.withValues(alpha: 0.35)),
                      Center(
                        child: _uploadingBanner
                            ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))
                            : Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.photo_camera_outlined, size: 18, color: fg),
                                  const SizedBox(width: 6),
                                  Text(
                                    has ? 'Change banner' : 'Upload banner',
                                    style: TextStyle(color: fg, fontWeight: FontWeight.w600),
                                  ),
                                ],
                              ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        if (_newBannerUrl != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text('New banner ready. Save changes to use it.', style: TextStyle(color: c.success, fontSize: 12)),
          ),
      ],
    );
  }

  Widget _basic(Profile profile) {
    final c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _bannerPicker(profile),
        const SizedBox(height: Insets.lg),
        Row(
          children: [
            Stack(
              alignment: Alignment.center,
              children: [
                Avatar(url: _newAvatarUrl ?? profile.avatarUrl, size: 76),
                if (_uploading)
                  Container(
                    width: 76,
                    height: 76,
                    decoration: BoxDecoration(color: c.bg.withValues(alpha: 0.6), shape: BoxShape.circle),
                    child: const Center(
                      child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2)),
                    ),
                  ),
              ],
            ),
            const SizedBox(width: Insets.lg),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SecondaryButton(
                    key: const Key('edit-avatar'),
                    label: _uploading ? 'Uploading…' : 'Change photo',
                    icon: Icons.photo_camera_outlined,
                    onPressed: _busyUploading || _saving ? null : _changeAvatar,
                  ),
                  if (_newAvatarUrl != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        'New photo ready. Save changes to use it.',
                        style: TextStyle(color: c.success, fontSize: 12),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: Insets.xl),
        _label('Display name'),
        TextField(
          key: const Key('edit-name'),
          controller: _name,
          maxLength: 60,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          decoration: const InputDecoration(hintText: 'Your full name', counterText: ''),
        ),
        const SizedBox(height: Insets.lg),
        _label('Username'),
        TextField(
          key: const Key('edit-username'),
          controller: _username,
          maxLength: 30,
          autocorrect: false,
          textInputAction: TextInputAction.next,
          decoration: const InputDecoration(hintText: 'yourhandle', prefixText: '@', counterText: ''),
        ),
        const SizedBox(height: Insets.lg),
        _label('Bio'),
        TextField(
          key: const Key('edit-bio'),
          controller: _bio,
          minLines: 3,
          maxLines: 6,
          maxLength: _bioMax,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(hintText: 'Tell the world about your art...'),
        ),
        const SizedBox(height: Insets.sm),
        _label('Location'),
        TextField(
          key: const Key('edit-location'),
          controller: _location,
          maxLength: 80,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(hintText: 'City, Country', counterText: ''),
        ),
        const SizedBox(height: Insets.xl),
        // The address is saved on its own, separately from "Save changes"
        GlassCard(
          padding: EdgeInsets.zero,
          child: ListTile(
            key: const Key('edit-address'),
            minTileHeight: 56,
            leading: Icon(Icons.place_outlined, color: c.accentText),
            title: const Text('Address', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
            subtitle: Text(
              'Private. Used for courier pickup and delivery.',
              style: TextStyle(color: c.text5, fontSize: 12),
            ),
            trailing: Icon(Icons.chevron_right_rounded, color: c.text5),
            onTap: () => Navigator.of(
              context,
            ).push(MaterialPageRoute<void>(builder: (_) => const AddressScreen())),
          ),
        ),
      ],
    );
  }

  Widget _availability() {
    final c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GlassCard(
          padding: const EdgeInsets.symmetric(horizontal: Insets.lg, vertical: Insets.sm),
          child: SwitchListTile(
            key: const Key('edit-available'),
            contentPadding: EdgeInsets.zero,
            value: _available,
            onChanged: (v) => setState(() => _available = v),
            title: const Text(
              'Available for projects',
              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
            ),
            subtitle: Text(
              'Show as available to potential clients',
              style: TextStyle(color: c.text5, fontSize: 12),
            ),
          ),
        ),
        const SizedBox(height: Insets.xl),
        _label('Response time'),
        ResponseTimePicker(
          key: const Key('edit-response-time'),
          value: _responseTime.text,
          onChanged: (v) => setState(() => _responseTime.text = v),
        ),
        const SizedBox(height: Insets.lg),
        _label('Tag / Role'),
        TextField(
          key: const Key('edit-tag'),
          controller: _tag,
          maxLength: 80,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(
            hintText: 'e.g. Artist, Illustrator, UI/UX Designer',
            counterText: '',
          ),
        ),
        const SizedBox(height: 6),
        Text('Comma-separated for multiple tags', style: TextStyle(color: c.text5, fontSize: 11)),
      ],
    );
  }

  // The custom size just added, so its price box opens ready to type
  String? _justAdded;

  /// Asks for width × height (inches) and the price, then adds the row.
  Future<void> _addCustomSize(CanvasCategory category, Map<String, int> prices) async {
    final added = await showDialog<({int w, int h, int price})>(
      context: context,
      builder: (_) => _CustomSizeDialog(category: category),
    );
    if (added == null || !mounted) return;
    final key = '${category.id}:${added.w}x${added.h}';
    setState(() {
      prices[key] = added.price;
      _justAdded = key;
    });
  }

  Widget _pricing() {
    final c = context.colors;
    final prices = _prices;
    if (prices == null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: Insets.xxl),
        child: Center(
          child: _pricesError == null
              ? const CircularProgressIndicator()
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _pricesError!,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: c.text3),
                    ),
                    const SizedBox(height: Insets.lg),
                    SecondaryButton(label: 'Try again', onPressed: _loadPrices),
                  ],
                ),
        ),
      );
    }

    final category = canvasCategories.firstWhere((x) => x.id == _category);
    int priced(CanvasCategory cat) => cat.sizes.where((s) => (prices[cat.keyFor(s)] ?? 0) > 0).length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Enter your price for each size you offer — artwork only, without frame. When a client picks that '
          'size, your price is used for their request automatically (frame, if they want one, is added on '
          'top). Leave a size blank and clients can still request a quote for it.',
          style: TextStyle(color: c.text5, fontSize: 12, height: 1.45),
        ),
        const SizedBox(height: Insets.lg),
        SizedBox(
          height: 44,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: canvasCategories.length,
            separatorBuilder: (_, _) => const SizedBox(width: Insets.sm),
            itemBuilder: (_, i) {
              final cat = canvasCategories[i];
              final n = priced(cat);
              return _Pill(
                label: n > 0 ? '${cat.label} · $n' : cat.label,
                selected: cat.id == _category,
                onTap: () => setState(() => _category = cat.id),
              );
            },
          ),
        ),
        const SizedBox(height: Insets.md),
        GlassCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: Insets.lg, vertical: Insets.sm),
                child: Row(
                  children: [
                    for (final h in const ['SIZE', 'YOUR PRICE (₹)'])
                      Expanded(
                        child: Text(
                          h,
                          style: TextStyle(
                            color: c.text5,
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.6,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              for (final s in [...category.sizes, ...customSizes(prices, category, includeUnpriced: true)])
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: Insets.lg, vertical: 6),
                  decoration: BoxDecoration(
                    border: Border(top: BorderSide(color: c.border)),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(s.label, style: TextStyle(color: c.text2, fontSize: 14)),
                            if (s.note != null) Text(s.note!, style: TextStyle(color: c.text5, fontSize: 10)),
                          ],
                        ),
                      ),
                      Expanded(
                        child: TextFormField(
                          key: ValueKey('price-${category.keyFor(s)}'),
                          autofocus: _justAdded == category.keyFor(s),
                          initialValue: prices[category.keyFor(s)]?.toString() ?? '',
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(8),
                          ],
                          decoration: const InputDecoration(hintText: 'Not offered', isDense: true),
                          onChanged: (raw) {
                            final n = int.tryParse(raw.trim()) ?? 0;
                            setState(() {
                              if (n > 0) {
                                prices[category.keyFor(s)] = n;
                              } else if (!category.sizes.contains(s)) {
                                // A custom size keeps its row until removed with ✕
                                prices[category.keyFor(s)] = 0;
                              } else {
                                prices.remove(category.keyFor(s));
                              }
                            });
                          },
                        ),
                      ),
                      if (!category.sizes.contains(s))
                        IconButton(
                          key: ValueKey('remove-${category.keyFor(s)}'),
                          tooltip: 'Remove ${s.label}',
                          icon: Icon(Icons.close_rounded, size: 18, color: c.text4),
                          onPressed: () => setState(() => prices.remove(category.keyFor(s))),
                        ),
                    ],
                  ),
                ),
              // Artists can offer sizes that aren't on the list
              InkWell(
                key: const Key('add-custom-size'),
                onTap: () => _addCustomSize(category, prices),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: Insets.lg, vertical: Insets.md),
                  decoration: BoxDecoration(border: Border(top: BorderSide(color: c.border))),
                  child: Row(
                    children: [
                      Icon(Icons.add_rounded, size: 18, color: c.text2),
                      const SizedBox(width: Insets.sm),
                      Text(
                        'Add a custom size',
                        style: TextStyle(color: c.text2, fontSize: 14, fontWeight: FontWeight.w500),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        if (!category.frameable)
          Padding(
            padding: const EdgeInsets.only(top: Insets.sm),
            child: Text(
              '${category.label} canvases are sold without a frame.',
              style: TextStyle(color: c.text5, fontSize: 11),
            ),
          ),
      ],
    );
  }
}

/// Rounded tab chip (purple tint when selected), like the website's tabs.
class _Pill extends StatelessWidget {
  const _Pill({super.key, required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return TextButton(
      onPressed: onTap,
      style: TextButton.styleFrom(
        minimumSize: const Size(44, 44),
        padding: const EdgeInsets.symmetric(horizontal: Insets.lg),
        foregroundColor: selected ? c.accentText : c.text4,
        backgroundColor: selected ? c.muted : Colors.transparent,
        side: BorderSide(color: selected ? c.borderCard : Colors.transparent),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.button)),
        textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
      ),
      child: Text(label),
    );
  }
}

/// "Add a custom size": width and height in inches, and the artist's price.
class _CustomSizeDialog extends StatefulWidget {
  const _CustomSizeDialog({required this.category});

  final CanvasCategory category;

  @override
  State<_CustomSizeDialog> createState() => _CustomSizeDialogState();
}

class _CustomSizeDialogState extends State<_CustomSizeDialog> {
  final _w = TextEditingController(), _h = TextEditingController(), _price = TextEditingController();
  String? _error;

  @override
  void dispose() {
    for (final c in [_w, _h, _price]) {
      c.dispose();
    }
    super.dispose();
  }

  void _save() {
    final w = int.tryParse(_w.text.trim()), h = int.tryParse(_h.text.trim());
    final price = int.tryParse(_price.text.trim());
    String? error;
    if (w == null || h == null || w < 4 || h < 4 || w > 120 || h > 120) {
      error = 'Width and height should be between 4 and 120 inches.';
    } else if (widget.category.sizes.any((s) => s.w == w && s.h == h)) {
      error = '$w" × $h" is already on the list. Set its price there.';
    } else if (price == null || price <= 0) {
      error = 'Enter your price for this size.';
    }
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    Navigator.of(context).pop((w: w!, h: h!, price: price!));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    Widget box(String label, TextEditingController ctrl, String key, {int max = 3}) => Expanded(
      child: TextField(
        key: Key(key),
        controller: ctrl,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(max)],
        decoration: InputDecoration(labelText: label, isDense: true),
        onSubmitted: (_) => _save(),
      ),
    );
    return AlertDialog(
      title: Text('Custom ${widget.category.label.toLowerCase()} size'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              box('Width (in)', _w, 'custom-w'),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: Insets.sm),
                child: Text('×', style: TextStyle(color: c.text4)),
              ),
              box('Height (in)', _h, 'custom-h'),
            ],
          ),
          const SizedBox(height: Insets.md),
          Row(children: [box('Your price (₹)', _price, 'custom-price', max: 8)]),
          const SizedBox(height: Insets.sm),
          Text(
            'Artwork only, without frame. Clients see it with the Ortists fee added.',
            style: TextStyle(color: c.text5, fontSize: 12, height: 1.4),
          ),
          if (_error != null) ...[
            const SizedBox(height: Insets.sm),
            Text(_error!, style: TextStyle(color: c.danger, fontSize: 12)),
          ],
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
        TextButton(key: const Key('custom-save'), onPressed: _save, child: const Text('Add size')),
      ],
    );
  }
}
