import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/auth/session.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/theme/widgets.dart';
import '../../../data/models/hiring.dart';
import '../../../data/models/profile.dart';
import '../../../data/repositories/hiring_repository.dart';
import '../../auth/widgets/login_prompt.dart';
import '../brief.dart';
import '../canvas_sizes.dart';
import '../hiring_format.dart';
import '../hiring_uploads.dart';
import '../providers/hiring_providers.dart';
import '../widgets/hiring_common.dart';

const _intendedUses = [
  'Personal',
  'Social Media',
  'Brand / Business',
  'Advertising',
  'Editorial',
  'Commercial Product',
];

/// The hire request form (the website's `HireModal`). It writes the same
/// `project_description` text the website does, so both read each other's
/// requests. Pops with the created [HireRequest].
///
/// Open it with [HireFormScreen.open], which also asks guests to log in and
/// then shows the new project.
class HireFormScreen extends ConsumerStatefulWidget {
  const HireFormScreen({super.key, required this.artist});

  final Profile artist;

  /// Shows the form for [artist] over the whole app. After a request is sent
  /// it opens the project page (`/hiring/projects/<id>`).
  static Future<void> open(BuildContext context, WidgetRef ref, Profile artist) async {
    if (!requireLogin(context, ref, action: 'hire an artist')) return;
    if (ref.read(authRepositoryProvider).currentUser?.id == artist.clerkId) {
      showSnack(context, "You can't send a hire request to yourself.");
      return;
    }
    final router = GoRouter.of(context);
    final container = ProviderScope.containerOf(context, listen: false);
    final created = await Navigator.of(context, rootNavigator: true).push<HireRequest>(
      MaterialPageRoute(fullscreenDialog: true, builder: (_) => HireFormScreen(artist: artist)),
    );
    if (created == null) return;
    container.invalidate(commissionsProvider);
    container.read(showMyProjectsProvider.notifier).request();
    await router.push('/hiring/projects/${created.id}');
  }

  @override
  ConsumerState<HireFormScreen> createState() => _HireFormScreenState();
}

class _HireFormScreenState extends ConsumerState<HireFormScreen> {
  final _brief = TextEditingController();
  final _details = TextEditingController();
  final _deliverables = TextEditingController();
  final _refInput = TextEditingController();
  final _budget = TextEditingController();

  bool _specificDate = true;
  DateTime? _deadline;
  final _intendedUse = <String>{};
  final _references = <String>[];
  bool _uploadingRefs = false;

  // Canvas size in inches. Listed sizes come from the price sheet; custom = any W × H.
  String _sizeCat = 'square';
  int? _sizeW, _sizeH;
  bool _withFrame = true; // the floating frame is optional

  /// The artist's own price per size. Null while loading.
  ArtistPricing? _pricing;
  String? _pricingError;

  bool _sending = false;
  String? _error;

  String get _artistName => widget.artist.displayName ?? widget.artist.username ?? 'Unknown';

  @override
  void initState() {
    super.initState();
    _loadPricing();
  }

  @override
  void dispose() {
    _brief.dispose();
    _details.dispose();
    _deliverables.dispose();
    _refInput.dispose();
    _budget.dispose();
    super.dispose();
  }

  Future<void> _loadPricing() async {
    setState(() => _pricingError = null);
    try {
      final pricing = await ref.read(hiringRepositoryProvider).artistPricing(widget.artist.clerkId);
      if (mounted) setState(() => _pricing = pricing);
    } on ApiException catch (e) {
      if (mounted) setState(() => _pricingError = e.message);
    }
  }

  // ── Prices for the picked size (same rules as the website) ──

  bool get _sizePicked => _sizeW != null && _sizeH != null;

  /// What the client pays for the artwork alone: the artist's own price for
  /// the size + platform fee. Null when the artist hasn't priced that size.
  int? get _clientArtPrice {
    final pricing = _pricing;
    if (!_sizePicked || pricing == null) return null;
    final own = artistSizePrice(pricing.sizePrices, _sizeCat, _sizeW!, _sizeH!);
    return own == null ? null : withPlatformFee(own);
  }

  /// A quote request: a size we don't list, or one the artist hasn't priced.
  bool get _needsQuote => _sizePicked && _clientArtPrice == null;

  ({int price, bool exact})? get _frame => _sizePicked ? framePrice(_sizeW!, _sizeH!, _sizeCat) : null;

  int? get _fixedPrice {
    final art = _clientArtPrice;
    if (art == null) return null;
    return art + (_withFrame ? (_frame?.price ?? 0) : 0);
  }

  // ── References ──

  void _addLink() {
    final value = _refInput.text.trim();
    if (value.isEmpty) return;
    setState(() {
      _references.add(value);
      _refInput.clear();
    });
  }

  Future<void> _uploadImages() async {
    final List<XFile> picked;
    try {
      picked = await ImagePicker().pickMultiImage(limit: 6);
    } on PlatformException {
      setState(() => _error = 'Could not open your photos. Check the app has permission to see them.');
      return;
    }
    if (picked.isEmpty || !mounted) return;
    setState(() {
      _uploadingRefs = true;
      _error = null;
    });
    try {
      final uploader = ref.read(hiringUploaderProvider);
      for (final file in picked.take(6)) {
        final url = await uploader.uploadReferenceImage(file);
        if (!mounted) return;
        setState(() => _references.add(url));
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _uploadingRefs = false);
    }
  }

  // ── Deadline ──

  Future<void> _pickDate() async {
    final today = DateUtils.dateOnly(DateTime.now());
    final picked = await showDatePicker(
      context: context,
      initialDate: _deadline ?? today,
      firstDate: today,
      lastDate: DateTime(today.year + 5),
      helpText: 'Project deadline',
    );
    if (picked != null && mounted) setState(() => _deadline = picked);
  }

  static String _isoDate(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  // ── Send ──

  Future<void> _submit() async {
    final user = ref.read(authRepositoryProvider).currentUser;
    if (user == null) {
      requireLogin(context, ref, action: 'hire an artist');
      return;
    }
    final pricing = _pricing;
    String? problem;
    if (pricing == null) {
      problem = "The artist's prices haven't loaded yet. Please try again in a moment.";
    } else if (!_sizePicked) {
      problem = 'Please choose a canvas size.';
    } else if (_needsQuote && !((num.tryParse(_budget.text.trim()) ?? 0) > 0)) {
      problem = 'Enter your budget for this custom size.';
    } else if (_specificDate && _deadline == null) {
      problem = 'Please set a project deadline.';
    } else if (_uploadingRefs) {
      problem = 'Please wait for your images to finish uploading.';
    }
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }

    setState(() {
      _sending = true;
      _error = null;
    });

    final w = _sizeW!, h = _sizeH!;
    final cat = categoryById(_sizeCat);
    final frame = _withFrame ? _frame : null;
    // Must stay word-for-word what HireModal.tsx writes: parseBrief reads it back
    final sizeLine =
        'Canvas size: ${cat.label} ${sizeLabel(w, h)}'
        '${frame != null
            ? ' (floating frame ₹${groupInr(frame.price)}${frame.exact ? '' : ', approx.'})'
            : cat.frameable
            ? ' (no frame — artwork only)'
            : ' (sold without a frame)'}';
    final deliverables = _deliverables.text;
    final description = [
      _brief.text,
      _details.text,
      sizeLine,
      if (deliverables.isNotEmpty) 'Deliverables: $deliverables',
      if (_references.isNotEmpty) 'References:\n${_references.join('\n')}',
    ].where((s) => s.isNotEmpty).join('\n\n');

    try {
      final created = await ref.read(hiringRepositoryProvider).create({
        'client_id': user.id,
        'client_name': user.name.isNotEmpty ? user.name : user.username,
        'client_avatar': user.imageUrl,
        'artist_id': 0,
        'artist_clerk_id': widget.artist.clerkId,
        'artist_name': _artistName,
        'artist_avatar': widget.artist.avatarUrl,
        'artist_location': widget.artist.location ?? 'Remote',
        'artist_rating': ?pricing!.rating,
        'project_title': 'Custom artwork — $_artistName',
        'project_description': description.isEmpty ? null : description,
        // Listed size → its fixed price; custom size → the client's budget
        'budget': _needsQuote ? num.parse(_budget.text.trim()) : _fixedPrice,
        'canvas_width_in': w,
        'canvas_height_in': h,
        'with_frame': frame != null,
        'frame_price': frame?.price,
        'deadline': _specificDate ? _isoDate(_deadline!) : null,
        'priority': 'High',
      });
      if (mounted) Navigator.of(context).pop(created);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _sending = false;
        });
      }
    }
  }

  // ── UI ──

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final a = widget.artist;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Close',
          icon: const Icon(Icons.close_rounded),
          onPressed: _sending ? null : () => Navigator.of(context).pop(),
        ),
        title: const Text('Hire request'),
      ),
      // No swipe-to-close keyboard here: on some phones (reported on OnePlus) the
      // keyboard shut the moment the Details box was tapped. Back closes it.
      body: ListView(
        padding: const EdgeInsets.fromLTRB(Insets.lg, Insets.sm, Insets.lg, Insets.xl),
        children: [
          // Who is being hired
          Row(
            children: [
              Face(url: a.avatarUrl, name: _artistName, size: 52),
              const SizedBox(width: Insets.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Eyebrow('Custom artwork', color: c.accent),
                    const SizedBox(height: 2),
                    Text(
                      _artistName,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600, height: 1.2),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      [
                        a.available ? 'Available now' : 'Busy',
                        if ((a.location ?? '').isNotEmpty) a.location!,
                      ].join(' · '),
                      style: TextStyle(color: a.available ? c.success : HiringTints.amber, fontSize: 12),
                    ),
                  ],
                ),
              ),
            ],
          ),

          const _Label('Brief'),
          _Field(
            innerLabel: 'Summary',
            hint: 'A short headline for what you need',
            child: _input(_brief, 'e.g. Landscape painting in watercolor, portrait in oil, abstract artwork in acrylic, traditional Indian art in mixed media…', lines: 2),
          ),
          const SizedBox(height: Insets.md),
          _Field(
            innerLabel: 'Details',
            hint: 'The more context you give, the better the proposal',
            child: _input(
              _details,
              'e.g. I want a beautiful mountain landscape with a river, trees and a sunset. The artwork should have a peaceful and natural feel.',
              lines: 4,
            ),
          ),

          const _Label('Deliverables'),
          _Field(
            hint: 'e.g. 1 portrait illustration + source files (.ai, .png)',
            child: _input(_deliverables, 'What should the artist deliver?', lines: 2),
          ),

          const _Label('Deadline'),
          _Field(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: Insets.sm,
                  runSpacing: Insets.sm,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    _Choice(
                      label: 'Specific date',
                      selected: _specificDate,
                      onTap: () => setState(() => _specificDate = true),
                    ),
                    _Choice(
                      label: 'Flexible',
                      selected: !_specificDate,
                      onTap: () => setState(() => _specificDate = false),
                    ),
                  ],
                ),
                const SizedBox(height: Insets.sm),
                if (_specificDate)
                  InkWell(
                    onTap: _pickDate,
                    borderRadius: BorderRadius.circular(Radii.button),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 44),
                      child: Row(
                        children: [
                          Icon(Icons.calendar_today_rounded, size: 16, color: c.text4),
                          const SizedBox(width: Insets.sm),
                          Text(
                            _deadline == null ? 'Choose a date' : shortDate(_deadline!),
                            style: TextStyle(color: _deadline == null ? c.text5 : c.text1, fontSize: 14),
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  Text('The artist will suggest a timeline', style: TextStyle(color: c.text5, fontSize: 12)),
              ],
            ),
          ),

          const _Label('Intended use'),
          _Field(
            hint: 'e.g. Home decoration, office interior, hotel, restaurant, personal gift, commercial use or book cover.',
            child: Wrap(
              spacing: Insets.sm,
              runSpacing: Insets.sm,
              children: [
                for (final use in _intendedUses)
                  _Choice(
                    label: use,
                    selected: _intendedUse.contains(use),
                    onTap: () => setState(() {
                      if (!_intendedUse.remove(use)) _intendedUse.add(use);
                    }),
                  ),
              ],
            ),
          ),

          const _Label('Canvas size'),
          _canvasSection(c),

          const _Label('References'),
          _referencesSection(c),

          // Only sizes without a fixed price need the client's own budget
          if (_needsQuote && _pricing != null) ...[
            const _Label('Budget'),
            _Field(
              hint: 'Your budget for this custom size — the artist replies with a quote',
              child: Row(
                children: [
                  Text(
                    '₹',
                    style: TextStyle(color: c.text5, fontSize: 14, fontWeight: FontWeight.w500),
                  ),
                  const SizedBox(width: Insets.sm),
                  Expanded(
                    child: _input(
                      _budget,
                      'Enter your budget',
                      keyboardType: TextInputType.number,
                      formatters: [FilteringTextInputFormatter.digitsOnly],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: const EdgeInsets.fromLTRB(Insets.lg, Insets.md, Insets.lg, Insets.md),
          decoration: BoxDecoration(
            color: c.bg,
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
                    child: Text(_error!, style: const TextStyle(color: HiringTints.softRed, fontSize: 13)),
                  ),
                )
              else
                Padding(
                  padding: const EdgeInsets.only(bottom: Insets.sm),
                  child: Text(
                    'No payment yet. The artist responds with a proposal.',
                    style: TextStyle(color: c.text5, fontSize: 12),
                  ),
                ),
              PrimaryButton(
                label: _sending ? 'Sending…' : 'Send hire request',
                loading: _sending,
                expand: true,
                onPressed: _submit,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _input(
    TextEditingController controller,
    String hint, {
    int lines = 1,
    TextInputType? keyboardType,
    List<TextInputFormatter>? formatters,
    ValueChanged<String>? onSubmitted,
  }) {
    final c = context.colors;
    return TextField(
      controller: controller,
      minLines: lines,
      maxLines: lines == 1 ? 1 : 8,
      keyboardType: keyboardType,
      inputFormatters: formatters,
      onSubmitted: onSubmitted,
      onChanged: (_) => setState(() {}),
      textCapitalization: keyboardType == null ? TextCapitalization.sentences : TextCapitalization.none,
      style: TextStyle(color: c.text2, fontSize: 14),
      decoration: InputDecoration(
        hintText: hint,
        hintMaxLines: 4,
        isDense: true,
        filled: false,
        contentPadding: const EdgeInsets.symmetric(vertical: 6),
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
      ),
    );
  }

  Widget _canvasSection(OrtistsColors c) {
    final pricing = _pricing;
    if (pricing == null) {
      return _Field(
        child: _pricingError == null
            ? const Padding(
                padding: EdgeInsets.symmetric(vertical: Insets.md),
                child: Center(
                  child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2)),
                ),
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    "Could not load this artist's prices. $_pricingError",
                    style: TextStyle(color: c.text3, fontSize: 13),
                  ),
                  const SizedBox(height: Insets.sm),
                  SecondaryButton(label: 'Try again', icon: Icons.refresh_rounded, onPressed: _loadPricing),
                ],
              ),
      );
    }

    final cat = categoryById(_sizeCat);
    final w = _sizeW, h = _sizeH;
    final frame = _frame;
    final isListed =
        w != null &&
        h != null &&
        [...cat.sizes, ...customSizes(_pricing?.sizePrices ?? const {}, cat)].any((s) => s.w == w && s.h == h);
    final price = _fixedPrice;

    return _Field(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Canvas shape
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final k in canvasCategories)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: _Choice(
                      label: k.label,
                      selected: _sizeCat == k.id,
                      solid: true,
                      onTap: () => setState(() {
                        _sizeCat = k.id;
                        _sizeW = null;
                        _sizeH = null;
                      }),
                    ),
                  ),
              ],
            ),
          ),
          if (!cat.frameable)
            Padding(
              padding: const EdgeInsets.only(top: Insets.sm),
              child: Text(
                '${cat.label} canvases are sold without a frame.',
                style: TextStyle(color: c.text5, fontSize: 11),
              ),
            ),
          const SizedBox(height: Insets.md),
          Wrap(
            spacing: Insets.sm,
            runSpacing: Insets.sm,
            children: [
              for (final s in [...cat.sizes, ...customSizes(pricing.sizePrices, cat)])
                Builder(
                  builder: (_) {
                    final own = artistSizePrice(pricing.sizePrices, _sizeCat, s.w, s.h);
                    return _Choice(
                      label: sizeLabel(s.w, s.h),
                      sub: own == null ? 'Quote' : inr(withPlatformFee(own)),
                      subColor: own == null ? c.text6 : c.success,
                      selected: w == s.w && h == s.h,
                      onTap: () => setState(() {
                        _sizeW = s.w;
                        _sizeH = s.h;
                      }),
                    );
                  },
                ),
            ],
          ),
          const SizedBox(height: Insets.md),

          // Custom size
          Wrap(
            spacing: Insets.sm,
            runSpacing: Insets.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'Custom:',
                style: TextStyle(color: c.text4, fontSize: 12, fontWeight: FontWeight.w600),
              ),
              _inchDropdown('W', 'Width in inches', w, (v) => setState(() => _sizeW = v)),
              Text('×', style: TextStyle(color: c.text5, fontSize: 12)),
              _inchDropdown('H', 'Height in inches', h, (v) => setState(() => _sizeH = v)),
              if (w != null && h != null)
                TextButton(
                  onPressed: () => setState(() {
                    _sizeW = null;
                    _sizeH = null;
                  }),
                  style: TextButton.styleFrom(foregroundColor: c.text4, minimumSize: const Size(44, 44)),
                  child: const Text('Clear'),
                ),
            ],
          ),

          // Price for the chosen size
          if (w != null && h != null) ...[
            const SizedBox(height: Insets.md),
            Divider(height: 1, color: c.border),
            const SizedBox(height: Insets.md),
            _priceRow(
              c,
              'Artwork · ${sizeLabel(w, h)}',
              _clientArtPrice == null ? 'Quote' : inr(_clientArtPrice!),
            ),
            if (frame != null) ...[
              // The floating frame is optional: untick to get the artwork only
              InkWell(
                onTap: () => setState(() => _withFrame = !_withFrame),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 44),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 24,
                        height: 24,
                        child: Checkbox(
                          value: _withFrame,
                          activeColor: c.accent,
                          onChanged: (v) => setState(() => _withFrame = v ?? false),
                        ),
                      ),
                      const SizedBox(width: Insets.sm),
                      Expanded(
                        child: Text(
                          'Floating frame · ${sizeLabel(w, h)}${frame.exact ? '' : ' (approx.)'}',
                          style: TextStyle(color: c.text4, fontSize: 12),
                        ),
                      ),
                      Text(
                        inr(frame.price),
                        style: TextStyle(
                          color: _withFrame ? c.text1 : c.text6,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          decoration: _withFrame ? null : TextDecoration.lineThrough,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (!_withFrame)
                Text('Artwork only — no frame included.', style: TextStyle(color: c.text6, fontSize: 11)),
            ] else
              Padding(
                padding: const EdgeInsets.only(top: Insets.sm),
                child: _priceRow(
                  c,
                  'Frame',
                  'Not available for ${cat.label.toLowerCase()} canvas',
                  muted: true,
                ),
              ),
            const SizedBox(height: Insets.sm),
            if (price != null)
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Price',
                      style: TextStyle(color: c.text2, fontSize: 14, fontWeight: FontWeight.w600),
                    ),
                  ),
                  Text(
                    inr(price),
                    style: TextStyle(color: c.success, fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                ],
              )
            else
              Text(
                isListed
                    ? "The artist hasn't set a price for this size yet — enter your budget below and they'll send a quote."
                    : 'Custom size — enter your budget below; the artist will send a quote.',
                style: TextStyle(color: c.text4, fontSize: 11, height: 1.4),
              ),
          ],
        ],
      ),
    );
  }

  Widget _priceRow(OrtistsColors c, String label, String value, {bool muted = false}) => Row(
    children: [
      Expanded(
        child: Text(label, style: TextStyle(color: c.text4, fontSize: 12)),
      ),
      const SizedBox(width: Insets.sm),
      Flexible(
        child: Text(
          value,
          textAlign: TextAlign.end,
          style: TextStyle(
            color: muted ? c.text5 : c.text1,
            fontSize: 12,
            fontWeight: muted ? FontWeight.w400 : FontWeight.w600,
          ),
        ),
      ),
    ],
  );

  Widget _inchDropdown(String placeholder, String label, int? value, ValueChanged<int?> onChanged) {
    final c = context.colors;
    return Semantics(
      label: label,
      child: Container(
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: Insets.md),
        decoration: BoxDecoration(
          color: c.input,
          borderRadius: BorderRadius.circular(Radii.pill),
          border: Border.all(color: c.muted),
        ),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<int>(
            value: customInches.contains(value) ? value : null,
            hint: Text(
              value != null ? '$value"' : placeholder,
              style: TextStyle(color: value != null ? c.text2 : c.text4, fontSize: 13),
            ),
            dropdownColor: const Color(0xFF1C1C1C),
            style: TextStyle(color: c.text2, fontSize: 13),
            iconSize: 18,
            items: [for (final n in customInches) DropdownMenuItem(value: n, child: Text('$n"'))],
            onChanged: onChanged,
          ),
        ),
      ),
    );
  }

  Widget _referencesSection(OrtistsColors c) {
    final images = [
      for (final (i, r) in _references.indexed)
        if (isImageUrl(r)) (i, r),
    ];
    final links = [
      for (final (i, r) in _references.indexed)
        if (!isImageUrl(r)) (i, r),
    ];

    return _Field(
      hint: 'e.g. Upload an inspiration image, share a website URL. This will help the artist understand your expectations.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _input(_refInput, 'https://...', keyboardType: TextInputType.url, onSubmitted: (_) => _addLink()),
          const SizedBox(height: Insets.sm),
          Wrap(
            spacing: Insets.sm,
            runSpacing: Insets.sm,
            children: [
              SecondaryButton(label: 'Add link', icon: Icons.add_rounded, onPressed: _addLink),
              SecondaryButton(
                label: _uploadingRefs ? 'Uploading…' : 'Upload images',
                icon: Icons.add_photo_alternate_outlined,
                onPressed: _uploadingRefs ? null : _uploadImages,
              ),
            ],
          ),
          if (images.isNotEmpty) ...[
            const SizedBox(height: Insets.md),
            Wrap(
              spacing: Insets.sm,
              runSpacing: Insets.sm,
              children: [
                for (final (i, url) in images)
                  SizedBox(
                    width: 72,
                    height: 72,
                    child: Stack(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: CachedNetworkImage(
                            imageUrl: url,
                            width: 72,
                            height: 72,
                            fit: BoxFit.cover,
                            placeholder: (_, _) => ColoredBox(color: c.subtle),
                            errorWidget: (_, _, _) => ColoredBox(
                              color: c.subtle,
                              child: Icon(Icons.broken_image_outlined, color: c.text5, size: 20),
                            ),
                          ),
                        ),
                        Positioned(
                          top: -10,
                          right: -10,
                          child: IconButton(
                            tooltip: 'Remove image',
                            constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                            icon: Container(
                              width: 22,
                              height: 22,
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.7),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.close_rounded, size: 13, color: Colors.white),
                            ),
                            onPressed: () => setState(() => _references.removeAt(i)),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ],
          for (final (i, link) in links)
            Row(
              children: [
                Expanded(
                  child: Text(
                    link,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: c.accentText, fontSize: 12),
                  ),
                ),
                IconButton(
                  tooltip: 'Remove link',
                  constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                  icon: Icon(Icons.close_rounded, size: 14, color: c.text5),
                  onPressed: () => setState(() => _references.removeAt(i)),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

/// Section caption ("BRIEF", "DEADLINE"…).
class _Label extends StatelessWidget {
  const _Label(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: Insets.xl, bottom: Insets.md),
    child: Eyebrow(text),
  );
}

/// The rounded box each group of inputs sits in.
class _Field extends StatelessWidget {
  const _Field({required this.child, this.innerLabel, this.hint});

  final Widget child;
  final String? innerLabel;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: Insets.lg, vertical: Insets.md),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(Radii.card),
        border: Border.all(color: c.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (innerLabel != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                innerLabel!.toUpperCase(),
                style: TextStyle(
                  color: c.text5,
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.8,
                ),
              ),
            ),
          child,
          if (hint != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(hint!, style: TextStyle(color: c.text6, fontSize: 11, height: 1.35)),
            ),
        ],
      ),
    );
  }
}

/// A selectable pill. [solid] fills with the accent when selected (shape tabs).
class _Choice extends StatelessWidget {
  const _Choice({
    required this.label,
    required this.selected,
    required this.onTap,
    this.sub,
    this.subColor,
    this.solid = false,
  });

  final String label;
  final String? sub;
  final Color? subColor;
  final bool selected;
  final bool solid;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final fill = !selected
        ? c.card
        : solid
        ? c.ink
        : c.muted;
    final line = !selected
        ? c.muted
        : solid
        ? c.ink
        : c.text4;
    final ink = !selected
        ? c.text3
        : solid
        ? c.onInk
        : c.text1;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: fill,
        shape: StadiumBorder(side: BorderSide(color: line)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44, minWidth: 44),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    label,
                    style: TextStyle(color: ink, fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                  if (sub != null)
                    Text(
                      sub!,
                      style: TextStyle(color: subColor ?? c.text5, fontSize: 10, fontWeight: FontWeight.w600),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
