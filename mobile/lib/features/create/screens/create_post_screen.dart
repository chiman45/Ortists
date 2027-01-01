import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_cropper/image_cropper.dart';
import 'package:image_picker/image_picker.dart';

import '../../../app/router.dart';
import '../../../core/api/api_exception.dart';
import '../../../core/auth/session.dart';
import '../../../core/theme/skeleton.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/theme/widgets.dart';
import '../../../data/repositories/post_repository.dart';
import '../../../data/repositories/upload_repository.dart';
import '../../feed/providers/feed_providers.dart';
import '../post_form.dart';
import '../providers/create_providers.dart';
import '../widgets/form_widgets.dart';

/// Where the address screen lives (owned by the profile feature).
const _addressRoute = '/profile/address';

/// One picked photo and how far it is on its way to storage.
class _Photo {
  _Photo(this.file);

  /// Replaced by the cropped copy when the user crops it.
  XFile file;
  PreparedImage? prepared;
  double progress = 0;

  /// Public URL once uploaded — kept so Retry never uploads it twice.
  String? url;
  bool failed = false;
}

/// The "Create" tab: pick photos, describe the work, publish.
/// Mirrors the website's `CreatePostModal`.
class CreatePostScreen extends ConsumerStatefulWidget {
  const CreatePostScreen({super.key});

  @override
  ConsumerState<CreatePostScreen> createState() => _CreatePostScreenState();
}

class _CreatePostScreenState extends ConsumerState<CreatePostScreen> {
  final _picker = ImagePicker();
  final _scroll = ScrollController();

  final _title = TextEditingController();
  final _desc = TextEditingController();
  final _price = TextEditingController();
  final _size = TextEditingController();
  final _typeOther = TextEditingController();
  final _mediumOther = TextEditingController(); // medium "Other": free-text technique
  final _techniqueOther = TextEditingController();
  final _styleOther = TextEditingController();
  final _location = TextEditingController();

  final List<_Photo> _photos = [];
  List<String> _types = [];
  List<String> _styles = [];
  String _medium = '';
  String _technique = '';
  bool _forSale = false;
  String _visibility = visibilities.first;
  bool _allowComments = true;
  bool _allowDownloads = false;

  bool _picking = false;
  bool _publishing = false;
  String? _status; // "Uploading photo 2 of 5…"
  String? _problem; // something the user must fix first
  String? _error; // publishing failed — offer Retry

  List<TextEditingController> get _controllers => [
    _title,
    _desc,
    _price,
    _size,
    _typeOther,
    _mediumOther,
    _techniqueOther,
    _styleOther,
    _location,
  ];

  @override
  void initState() {
    super.initState();
    _price.addListener(_onTyped);
    _title.addListener(_clearProblem);
    _desc.addListener(_clearProblem);
    _recoverLostPhotos();
  }

  @override
  void dispose() {
    for (final c in _controllers) {
      c.dispose();
    }
    _scroll.dispose();
    super.dispose();
  }

  void _onTyped() => setState(() => _problem = null); // refreshes the buyer price line

  void _clearProblem() {
    if (_problem != null) setState(() => _problem = null);
  }

  // ── Photos ────────────────────────────────────────────────────────────────

  /// Android can close the app while the camera is open; pick up the photo
  /// it took once we are back.
  Future<void> _recoverLostPhotos() async {
    if (!Platform.isAndroid) return;
    try {
      final lost = await _picker.retrieveLostData();
      final files = lost.files;
      if (lost.isEmpty || files == null || !mounted) return;
      _addPhotos(files);
    } catch (_) {
      // Nothing to recover
    }
  }

  void _addPhotos(List<XFile> files) {
    final room = maxPhotos - _photos.length;
    setState(() {
      _photos.addAll(files.take(room).map(_Photo.new));
      _problem = files.length > room
          ? 'You can add up to $maxPhotos photos — the extra ones were left out.'
          : null;
    });
  }

  Future<void> _pick(ImageSource source) async {
    if (_picking || _publishing) return;
    final room = maxPhotos - _photos.length;
    if (room <= 0) {
      setState(() => _problem = 'You can add up to $maxPhotos photos.');
      return;
    }
    setState(() => _picking = true);
    try {
      if (source == ImageSource.camera) {
        final shot = await _picker.pickImage(source: ImageSource.camera);
        if (shot != null && mounted) _addPhotos([shot]);
      } else {
        final picked = await _picker.pickMultiImage(limit: room);
        if (picked.isNotEmpty && mounted) _addPhotos(picked);
      }
    } on PlatformException catch (e) {
      if (!mounted) return;
      final denied = e.code.contains('denied');
      setState(() {
        _problem = source == ImageSource.camera
            ? (denied
                  ? 'Ortists needs camera access. Allow it in your phone settings and try again.'
                  : "Couldn't open the camera. Please try again.")
            : (denied
                  ? 'Ortists needs access to your photos. Allow it in your phone settings and try again.'
                  : "Couldn't open your photos. Please try again.");
      });
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  /// Opens the crop screen for one photo; the cropped copy replaces it.
  Future<void> _cropPhoto(_Photo p) async {
    if (_picking || _publishing) return;
    final c = context.colors;
    setState(() => _picking = true);
    try {
      final cropped = await ImageCropper().cropImage(
        sourcePath: p.file.path,
        compressQuality: 95,
        uiSettings: [
          AndroidUiSettings(
            toolbarTitle: 'Crop photo',
            toolbarColor: c.bg,
            statusBarLight: false,
            toolbarWidgetColor: c.text1,
            backgroundColor: c.bg,
            activeControlsWidgetColor: c.accent,
            lockAspectRatio: false,
            aspectRatioPresets: const [
              CropAspectRatioPreset.original,
              CropAspectRatioPreset.square,
              CropAspectRatioPreset.ratio4x3,
              CropAspectRatioPreset.ratio3x2,
              CropAspectRatioPreset.ratio16x9,
            ],
          ),
          IOSUiSettings(title: 'Crop photo'),
        ],
      );
      if (cropped == null || !mounted) return;
      setState(() {
        // A new image: forget anything prepared or uploaded for the old one
        p
          ..file = XFile(cropped.path, mimeType: 'image/jpeg')
          ..prepared = null
          ..url = null
          ..progress = 0
          ..failed = false;
      });
    } on PlatformException {
      if (mounted) setState(() => _problem = "Couldn't open the crop screen. Please try again.");
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  void _removePhoto(_Photo p) => setState(() {
    _photos.remove(p);
    _error = null;
  });

  void _reorder(int from, int to) => setState(() {
    _photos.insert(to, _photos.removeAt(from));
  });

  // ── Publish ───────────────────────────────────────────────────────────────

  /// Why the post can't be published yet, or null when it can
  /// (same checks as the website's Continue button).
  String? _validate() {
    if (_photos.isEmpty) return 'Add at least one photo first.';
    if (_forSale) {
      if (_title.text.trim().isEmpty) return 'Add a title to continue.';
      if ((int.tryParse(_price.text) ?? 0) <= 0) return 'Add a price to continue.';
    } else if (_title.text.trim().isEmpty && _desc.text.trim().isEmpty) {
      return 'Write a title or a caption to continue.';
    }
    return null;
  }

  Future<void> _publish() async {
    if (_publishing) return;
    FocusScope.of(context).unfocus();
    final user = ref.read(authRepositoryProvider).currentUser;
    if (user == null) {
      setState(() => _problem = "You're signed out — please log in again.");
      return;
    }
    final problem = _validate();
    if (problem != null) {
      setState(() {
        _problem = problem;
        _error = null;
      });
      return;
    }

    setState(() {
      _publishing = true;
      _problem = null;
      _error = null;
      _status = _forSale ? 'Checking your pickup address…' : 'Getting your photos ready…';
    });

    try {
      // Sold artworks are collected by courier, so selling needs an address
      if (_forSale && !await ref.refresh(hasPickupAddressProvider.future)) {
        if (mounted) setState(() => _problem = 'Add your pickup address to list this artwork for sale.');
        return;
      }

      final uploads = ref.read(uploadRepositoryProvider);
      for (var i = 0; i < _photos.length; i++) {
        final p = _photos[i];
        if (p.url != null) continue;
        if (mounted) {
          setState(() {
            p.failed = false;
            p.progress = 0;
            _status = 'Uploading photo ${i + 1} of ${_photos.length}…';
          });
        }
        try {
          final img = p.prepared ??= await prepareImage(p.file);
          p.url = await uploads.uploadImage(
            img.bytes,
            bucket: UploadRepository.postMedia,
            name: img.name,
            onProgress: (v) {
              if (mounted) setState(() => p.progress = v);
            },
          );
          p.prepared = null; // free the memory
        } catch (_) {
          p.failed = true;
          rethrow;
        }
      }

      if (mounted) setState(() => _status = 'Saving your post…');
      final post = await ref
          .read(postRepositoryProvider)
          .create(
            buildPostBody(
              author: user,
              imageUrls: [for (final p in _photos) p.url!],
              forSale: _forSale,
              title: _title.text,
              description: _desc.text,
              price: _forSale ? _price.text : '',
              dimensions: _forSale ? _size.text : '',
              types: _types,
              typeOther: _typeOther.text,
              medium: _medium,
              technique: _medium == otherOption ? _mediumOther.text : _technique,
              techniqueOther: _techniqueOther.text,
              styles: _styles,
              styleOther: _styleOther.text,
              location: _location.text,
              visibility: _visibility,
              allowComments: _allowComments,
              allowDownloads: _allowDownloads,
            ),
          );

      ref.invalidate(feedProvider);
      if (!mounted) return;
      _reset();
      context.go(Routes.post(post.id));
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Something went wrong — please try again.');
    } finally {
      if (mounted) {
        setState(() {
          _publishing = false;
          _status = null;
        });
      }
    }
  }

  void _reset() {
    for (final c in _controllers) {
      c.clear();
    }
    setState(() {
      _photos.clear();
      _types = [];
      _styles = [];
      _medium = '';
      _technique = '';
      _forSale = false;
      _visibility = visibilities.first;
      _allowComments = true;
      _allowDownloads = false;
      _problem = null;
      _error = null;
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  Future<void> _addAddress() async {
    await context.push(_addressRoute);
    if (mounted) ref.invalidate(hasPickupAddressProvider);
  }

  // ── UI ────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('New post')),
      body: session.when(
        loading: () => const FormSkeleton(fields: 5),
        error: (_, _) => Center(
          child: SecondaryButton(label: 'Try again', onPressed: () => ref.invalidate(sessionProvider)),
        ),
        data: (s) => s.isSignedIn ? _form(context) : const _GuestState(),
      ),
    );
  }

  Widget _form(BuildContext context) {
    final c = context.colors;
    final busy = _publishing;
    final techniques = _medium == 'Physical'
        ? physicalTechniques
        : _medium == 'Digital'
        ? digitalTechniques
        : const <String>[];
    final price = int.tryParse(_price.text) ?? 0;

    return Column(
      children: [
        Expanded(
          child: AbsorbPointer(
            absorbing: busy,
            child: ListView(
              controller: _scroll,
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.fromLTRB(Insets.lg, Insets.sm, Insets.lg, Insets.xl),
              children: [
                Text('What have you been working on?', style: TextStyle(color: c.text4, fontSize: 13)),
                const SizedBox(height: Insets.lg),
                _photosSection(c),
                const SizedBox(height: Insets.xl),

                // For sale
                SwitchRow(
                  key: const Key('for-sale'),
                  label: 'For sale in the gallery',
                  subtitle: 'List this one artwork with a price and size',
                  value: _forSale,
                  onChanged: (v) => setState(() {
                    _forSale = v;
                    _problem = null;
                  }),
                ),
                if (_forSale) ...[const SizedBox(height: Insets.md), _saleSection(c, price)],
                const SizedBox(height: Insets.xl),

                FieldLabel('Title', required: _forSale),
                TextField(
                  key: const Key('title'),
                  controller: _title,
                  maxLength: maxTitleLength,
                  textCapitalization: TextCapitalization.sentences,
                  textInputAction: TextInputAction.next,
                  decoration: InputDecoration(
                    hintText: "What's the piece called?",
                    helperText: _forSale ? null : 'Leave it empty to use your caption as the title.',
                  ),
                ),
                const SizedBox(height: Insets.md),

                FieldLabel(_forSale ? 'Description' : 'Caption'),
                TextField(
                  key: const Key('description'),
                  controller: _desc,
                  minLines: 4,
                  maxLines: 8,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(
                    hintText: _forSale
                        ? 'What is it, how was it made, anything a buyer should know.'
                        : "What's the story behind it? Mention the size too.",
                  ),
                ),
                const SizedBox(height: Insets.xl),

                // Artwork type → category + tags
                FieldLabel(
                  'Artwork type',
                  trailing: '${_types.length}/$maxArtworkTypes selected',
                  trailingActive: _types.length == maxArtworkTypes,
                ),
                OptionChips(
                  options: artworkTypes,
                  selected: _types,
                  max: maxArtworkTypes,
                  onChanged: (v) => setState(() => _types = v),
                ),
                if (_types.contains(otherOption))
                  _otherField(_typeOther, 'What kind of work is it?', const Key('type-other')),
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    'The first one you pick is the category; all of them become tags.',
                    style: TextStyle(color: c.text5, fontSize: 11),
                  ),
                ),
                const SizedBox(height: Insets.xl),

                // Medium + technique
                const FieldLabel('Medium'),
                OptionChips(
                  options: mediums,
                  selected: [if (_medium.isNotEmpty) _medium],
                  onChanged: (v) => setState(() {
                    _medium = v.firstOrNull ?? '';
                    _technique = '';
                  }),
                ),
                if (_medium == otherOption)
                  _otherField(_mediumOther, 'Embroidery, clay, found objects…', const Key('medium-other'))
                else if (_medium.isNotEmpty) ...[
                  const SizedBox(height: Insets.sm),
                  const FieldLabel('Technique'),
                  OptionChips(
                    options: techniques,
                    selected: [if (_technique.isNotEmpty) _technique],
                    onChanged: (v) => setState(() => _technique = v.firstOrNull ?? ''),
                  ),
                  if (_technique == otherOption)
                    _otherField(_techniqueOther, 'How did you make it?', const Key('technique-other')),
                ],
                const SizedBox(height: Insets.xl),

                // Style
                FieldLabel(
                  'Style',
                  trailing: 'up to $maxStyles',
                  trailingActive: _styles.length == maxStyles,
                ),
                OptionChips(
                  options: artStyles,
                  selected: _styles,
                  max: maxStyles,
                  onChanged: (v) => setState(() => _styles = v),
                ),
                if (_styles.contains(otherOption))
                  _otherField(_styleOther, 'How would you describe the look?', const Key('style-other')),
                const SizedBox(height: Insets.xl),

                const FieldLabel('Location (optional)'),
                TextField(
                  controller: _location,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(hintText: 'e.g. Jaipur, Rajasthan'),
                ),
                const SizedBox(height: Insets.xl),

                // Settings
                const FieldLabel('Visibility'),
                OptionChips(
                  options: visibilities,
                  selected: [_visibility],
                  onChanged: (v) => setState(() => _visibility = v.firstOrNull ?? _visibility),
                ),
                const SizedBox(height: Insets.sm),
                SwitchRow(
                  label: 'Allow comments',
                  value: _allowComments,
                  onChanged: (v) => setState(() => _allowComments = v),
                ),
                if (!_forSale) ...[
                  const SizedBox(height: Insets.sm),
                  SwitchRow(
                    label: 'Allow downloads',
                    value: _allowDownloads,
                    onChanged: (v) => setState(() => _allowDownloads = v),
                  ),
                ],
              ],
            ),
          ),
        ),
        _bottomBar(c),
      ],
    );
  }

  Widget _otherField(TextEditingController controller, String hint, Key key) => Padding(
    padding: const EdgeInsets.only(top: Insets.xs, bottom: Insets.xs),
    child: TextField(
      key: key,
      controller: controller,
      textCapitalization: TextCapitalization.sentences,
      decoration: InputDecoration(hintText: hint),
    ),
  );

  Widget _photosSection(OrtistsColors c) {
    if (_photos.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(Insets.xl),
        decoration: BoxDecoration(
          color: c.card,
          borderRadius: BorderRadius.circular(Radii.card),
          border: Border.all(color: c.border),
        ),
        child: Column(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(color: c.accent.withValues(alpha: 0.15), shape: BoxShape.circle),
              child: Icon(Icons.add_photo_alternate_outlined, color: c.accentText),
            ),
            const SizedBox(height: Insets.md),
            Text(
              'Add photos of your work',
              style: TextStyle(color: c.text2, fontSize: 15, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: Insets.xs),
            Text(
              'Main image first, then close-ups or other angles — up to $maxPhotos.',
              textAlign: TextAlign.center,
              style: TextStyle(color: c.text5, fontSize: 12),
            ),
            const SizedBox(height: Insets.lg),
            _pickButtons(),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: 112,
          child: ReorderableListView.builder(
            scrollDirection: Axis.horizontal,
            buildDefaultDragHandles: !_publishing,
            proxyDecorator: (child, _, _) => Material(type: MaterialType.transparency, child: child),
            itemCount: _photos.length,
            onReorderItem: _reorder,
            itemBuilder: (context, i) {
              final p = _photos[i];
              return Padding(
                key: ObjectKey(p),
                padding: const EdgeInsets.only(right: Insets.sm),
                child: _PhotoTile(
                  photo: p,
                  isCover: i == 0,
                  index: i,
                  onRemove: _publishing ? null : () => _removePhoto(p),
                  onCrop: _publishing ? null : () => _cropPhoto(p),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: Insets.sm),
        Text(
          '${_photos.length} of $maxPhotos · the first photo is the cover. Tap the crop button to crop, hold and drag to reorder.',
          style: TextStyle(color: c.text5, fontSize: 11),
        ),
        if (_photos.length < maxPhotos) ...[const SizedBox(height: Insets.md), _pickButtons()],
      ],
    );
  }

  Widget _pickButtons() => Row(
    children: [
      Expanded(
        child: SecondaryButton(
          key: const Key('pick-gallery'),
          label: 'Gallery',
          icon: Icons.photo_library_outlined,
          onPressed: _picking ? null : () => _pick(ImageSource.gallery),
        ),
      ),
      const SizedBox(width: Insets.sm),
      Expanded(
        child: SecondaryButton(
          key: const Key('pick-camera'),
          label: 'Camera',
          icon: Icons.photo_camera_outlined,
          onPressed: _picking ? null : () => _pick(ImageSource.camera),
        ),
      ),
    ],
  );

  Widget _saleSection(OrtistsColors c, int price) {
    final address = ref.watch(hasPickupAddressProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Selling is blocked until there is a pickup address
        address.when(
          skipLoadingOnRefresh: false,
          loading: () => Padding(
            padding: const EdgeInsets.only(bottom: Insets.md),
            child: Row(
              children: [
                const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                const SizedBox(width: Insets.sm),
                Text('Checking your pickup address…', style: TextStyle(color: c.text4, fontSize: 13)),
              ],
            ),
          ),
          error: (e, _) => Padding(
            padding: const EdgeInsets.only(bottom: Insets.md),
            child: ErrorBanner(
              message: e is ApiException ? e.message : "Couldn't check your pickup address.",
              onRetry: () => ref.invalidate(hasPickupAddressProvider),
            ),
          ),
          data: (has) => has
              ? const SizedBox.shrink()
              : Padding(
                  padding: const EdgeInsets.only(bottom: Insets.md),
                  child: Container(
                    key: const Key('address-required'),
                    padding: const EdgeInsets.all(Insets.lg),
                    decoration: BoxDecoration(
                      color: c.followYellow.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(Radii.card),
                      border: Border.all(color: c.followYellow.withValues(alpha: 0.35)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.local_shipping_outlined, size: 18, color: c.followYellow),
                            const SizedBox(width: Insets.sm),
                            const Expanded(
                              child: Text(
                                'Add your pickup address',
                                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: Insets.xs),
                        Text(
                          "You can't list an artwork for sale without one. The courier collects sold "
                          'artworks from this address. Buyers and other users never see it.',
                          style: TextStyle(color: c.text3, fontSize: 13, height: 1.35),
                        ),
                        const SizedBox(height: Insets.md),
                        PrimaryButton(
                          key: const Key('add-address'),
                          label: 'Add pickup address',
                          icon: Icons.add_location_alt_outlined,
                          onPressed: _addAddress,
                        ),
                      ],
                    ),
                  ),
                ),
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const FieldLabel('Your price', required: true),
                  TextField(
                    key: const Key('price'),
                    controller: _price,
                    keyboardType: TextInputType.number,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(8),
                    ],
                    decoration: const InputDecoration(prefixText: '₹ ', hintText: '0'),
                  ),
                ],
              ),
            ),
            const SizedBox(width: Insets.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const FieldLabel('Size'),
                  TextField(
                    key: const Key('size'),
                    controller: _size,
                    decoration: const InputDecoration(hintText: '40 × 60 cm, A3 print…'),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: Insets.sm),
        if (price > 0)
          BuyerPriceNote(symbol: '₹', artistPrice: formatInr(price), buyerPrice: formatInr(buyerPrice(price)))
        else
          Text(
            'Enter the amount you want for the piece. Buyers see it with the 30% Ortists platform fee added.',
            style: TextStyle(color: c.text4, fontSize: 12, height: 1.35),
          ),
        const SizedBox(height: 2),
        Text('Payments always go through in ₹.', style: TextStyle(color: c.text5, fontSize: 11)),
      ],
    );
  }

  Widget _bottomBar(OrtistsColors c) {
    final done = _photos.where((p) => p.url != null).length;
    final current = _photos.where((p) => p.url == null).firstOrNull?.progress ?? 0;
    final overall = _photos.isEmpty ? 0.0 : (done + current) / _photos.length;
    final blocked = _forSale && ref.watch(hasPickupAddressProvider).value == false;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: c.bg,
        border: Border(top: BorderSide(color: c.border)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Insets.lg, Insets.md, Insets.lg, Insets.md),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_error != null) ...[
                ErrorBanner(
                  key: const Key('publish-error'),
                  message: "Couldn't publish: $_error",
                  onRetry: _publishing ? null : _publish,
                ),
                const SizedBox(height: Insets.sm),
              ] else if (_problem != null) ...[
                ErrorBanner(key: const Key('publish-problem'), message: _problem!),
                const SizedBox(height: Insets.sm),
              ],
              if (_publishing) ...[
                Text(_status ?? 'Publishing…', style: TextStyle(color: c.text3, fontSize: 12)),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(Radii.pill),
                  child: LinearProgressIndicator(
                    key: const Key('publish-progress'),
                    value: overall >= 1 ? null : overall, // all uploaded → saving
                    minHeight: 4,
                    backgroundColor: c.subtle,
                    color: c.accent,
                  ),
                ),
                const SizedBox(height: Insets.sm),
              ],
              PrimaryButton(
                key: const Key('publish'),
                label: _publishing ? 'Publishing…' : 'Publish',
                icon: Icons.send_rounded,
                expand: true,
                loading: _publishing,
                onPressed: blocked ? null : _publish,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A square thumbnail with its upload progress and a remove button.
class _PhotoTile extends StatelessWidget {
  const _PhotoTile({required this.photo, required this.isCover, required this.index, this.onRemove, this.onCrop});

  final _Photo photo;
  final bool isCover;
  final int index;
  final VoidCallback? onRemove;
  final VoidCallback? onCrop;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final uploading = photo.url == null && photo.progress > 0 && !photo.failed;
    return SizedBox(
      width: 112,
      height: 112,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(Radii.input),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.file(
              File(photo.file.path),
              fit: BoxFit.cover,
              cacheWidth: 336,
              semanticLabel: 'Photo ${index + 1}',
              errorBuilder: (_, _, _) => ColoredBox(
                color: c.subtle,
                child: Icon(Icons.image_outlined, color: c.text5),
              ),
            ),
            if (isCover)
              Positioned(
                left: 6,
                bottom: 8,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(color: c.accent, borderRadius: BorderRadius.circular(Radii.pill)),
                  child: const Text(
                    'Cover',
                    style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            if (photo.url != null || photo.failed)
              Positioned(
                right: 6,
                bottom: 8,
                child: Container(
                  width: 20,
                  height: 20,
                  decoration: BoxDecoration(
                    color: photo.failed ? c.danger : c.success,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    photo.failed ? Icons.priority_high_rounded : Icons.check_rounded,
                    size: 14,
                    color: Colors.white,
                    semanticLabel: photo.failed ? 'Upload failed' : 'Uploaded',
                  ),
                ),
              ),
            // Upload progress for this photo
            if (uploading)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: LinearProgressIndicator(
                  value: photo.progress,
                  minHeight: 4,
                  backgroundColor: c.bg.withValues(alpha: 0.6),
                  color: c.accent,
                ),
              ),
            if (onCrop != null)
              Positioned(
                top: 0,
                left: 0,
                child: Semantics(
                  button: true,
                  label: 'Crop photo ${index + 1}',
                  child: GestureDetector(
                    key: Key('crop-photo-$index'),
                    behavior: HitTestBehavior.opaque,
                    onTap: onCrop,
                    // 44px tap area around a small round button
                    child: SizedBox(
                      width: 44,
                      height: 44,
                      child: Align(
                        alignment: const Alignment(-0.6, -0.6),
                        child: Container(
                          width: 24,
                          height: 24,
                          decoration: BoxDecoration(
                            color: c.bg.withValues(alpha: 0.75),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.crop_rounded, size: 14, color: Colors.white),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            if (onRemove != null)
              Positioned(
                top: 0,
                right: 0,
                child: Semantics(
                  button: true,
                  label: 'Remove photo ${index + 1}',
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: onRemove,
                    // 44px tap area around a small round button
                    child: SizedBox(
                      width: 44,
                      height: 44,
                      child: Align(
                        alignment: const Alignment(0.6, -0.6),
                        child: Container(
                          width: 24,
                          height: 24,
                          decoration: BoxDecoration(
                            color: c.bg.withValues(alpha: 0.75),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.close_rounded, size: 15, color: Colors.white),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _GuestState extends StatelessWidget {
  const _GuestState();

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(Insets.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.add_photo_alternate_outlined, size: 44, color: c.accentText),
            const SizedBox(height: Insets.md),
            const Text(
              'Log in to post your work',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: Insets.xs),
            Text(
              'Share finished pieces, build your portfolio and sell originals in the gallery.',
              textAlign: TextAlign.center,
              style: TextStyle(color: c.text4),
            ),
            const SizedBox(height: Insets.xl),
            PrimaryButton(
              key: const Key('create-login'),
              label: 'Log in',
              onPressed: () => context.push(Routes.login),
            ),
            const SizedBox(height: Insets.sm),
            TextButton(
              style: TextButton.styleFrom(minimumSize: const Size(44, 44)),
              onPressed: () => context.push(Routes.signUp),
              child: const Text('Create an account'),
            ),
          ],
        ),
      ),
    );
  }
}
