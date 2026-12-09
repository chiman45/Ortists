import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/theme/widgets.dart';
import '../../../data/models/address.dart';
import '../../../data/repositories/address_repository.dart';
import '../providers/profile_providers.dart';

final _sixDigits = RegExp(r'^\d{6}$');

/// Add a new address, or edit [initial]. Saves by itself (as the default
/// address) and reports the result through [onSaved].
///
/// Mirrors the website's `AddressEditor`: the address is collected in parts
/// because the courier needs a complete one, and the pincode is checked with
/// the courier as soon as it is typed.
class AddressForm extends ConsumerStatefulWidget {
  const AddressForm({
    super.key,
    this.initial,
    required this.onSaved,
    this.onCancel,
    this.saveLabel = 'Save address',
    this.defaultName = '',
  });

  final Address? initial;
  final void Function(Address) onSaved;
  final VoidCallback? onCancel;
  final String saveLabel;

  /// Pre-fills the name on a new address.
  final String defaultName;

  @override
  ConsumerState<AddressForm> createState() => _AddressFormState();
}

class _AddressFormState extends ConsumerState<AddressForm> {
  late final TextEditingController _name, _phone, _pincode, _house, _area, _landmark, _city;
  String _state = '';

  /// The pincode being checked (set a moment after the 6th digit is typed).
  String? _pin;
  Timer? _debounce;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final a = widget.initial;
    final parts = AddressParts.split(a?.addressLine ?? '');
    _name = TextEditingController(text: a?.name ?? widget.defaultName);
    _phone = TextEditingController(text: a?.phone ?? '');
    _pincode = TextEditingController(text: a?.pincode ?? '');
    _house = TextEditingController(text: parts.house);
    _area = TextEditingController(text: parts.area);
    _landmark = TextEditingController(text: parts.landmark);
    _city = TextEditingController(text: a?.city ?? '');
    _state = a?.state ?? '';
    if (_sixDigits.hasMatch(_pincode.text.trim())) _pin = _pincode.text.trim();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    for (final c in [_name, _phone, _pincode, _house, _area, _landmark, _city]) {
      c.dispose();
    }
    super.dispose();
  }

  void _onPincodeChanged(String value) {
    _debounce?.cancel();
    final pin = value.trim();
    if (!_sixDigits.hasMatch(pin)) {
      if (_pin != null) setState(() => _pin = null);
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 250), () {
      if (mounted) setState(() => _pin = pin);
    });
  }

  /// Fills city and state in from the pincode (the user can still change them).
  void _applyPincode(PincodeInfo info) {
    if (!info.found || info.city == null || info.state == null) return;
    if (_pincode.text.trim() != info.pincode) return;
    setState(() {
      _city.text = info.city!;
      _state = info.state!;
    });
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    final digits = _phone.text.replaceAll(RegExp(r'\D'), '');
    final phone = digits.length > 10 ? digits.substring(digits.length - 10) : digits;
    final pincode = _pincode.text.trim();
    final house = _house.text.trim();
    final area = _area.text.trim();
    final city = _city.text.trim();
    final info = _sixDigits.hasMatch(pincode) ? ref.read(pincodeInfoProvider(pincode)).value : null;

    final problem = name.isEmpty
        ? 'Enter the full name of the person at this address.'
        : phone.length != 10
        ? 'Enter a 10-digit phone number.'
        : !_sixDigits.hasMatch(pincode)
        ? 'Enter a 6-digit pincode.'
        : info != null && !info.found && !info.pickup
        ? "We couldn't find pincode $pincode. Please check it."
        : house.isEmpty
        ? 'Enter the house or flat number and building.'
        : area.isEmpty
        ? 'Enter the street, area or locality.'
        : city.isEmpty || _state.isEmpty
        ? 'Enter the city and state.'
        : null;
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }

    final line = AddressParts(house: house, area: area, landmark: _landmark.text.trim()).join();
    setState(() {
      _error = null;
      _saving = true;
    });
    try {
      final repo = ref.read(addressRepositoryProvider);
      final initial = widget.initial;
      final saved = initial == null
          ? await repo.create(
              name: name,
              phone: phone,
              addressLine: line,
              city: city,
              state: _state,
              pincode: pincode,
              isDefault: true,
            )
          : await repo.update(
              initial.id,
              name: name,
              phone: phone,
              addressLine: line,
              city: city,
              state: _state,
              pincode: pincode,
              isDefault: true,
            );
      ref.invalidate(myAddressProvider);
      if (mounted) widget.onSaved(saved);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final pin = _pin;
    List<String> localities = const [];
    if (pin != null) {
      ref.listen(pincodeInfoProvider(pin), (_, next) {
        final info = next.value;
        if (info != null) _applyPincode(info);
      });
      localities = ref.watch(pincodeInfoProvider(pin)).value?.localities ?? const [];
    }
    final states = _state.isNotEmpty && !indianStates.contains(_state) ? [_state, ...indianStates] : indianStates;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _Field(
          fieldKey: const Key('address-name'),
          label: 'Full name',
          controller: _name,
          autofillHints: const [AutofillHints.name],
          capitalization: TextCapitalization.words,
        ),
        _Field(
          fieldKey: const Key('address-phone'),
          label: 'Phone number',
          controller: _phone,
          hint: '10-digit mobile number',
          keyboardType: TextInputType.phone,
          autofillHints: const [AutofillHints.telephoneNumber],
          formatters: [FilteringTextInputFormatter.allow(RegExp(r'[\d+ ]'))],
        ),
        // Pincode first: it fills in the city and state and is checked with the courier
        _Field(
          fieldKey: const Key('address-pincode'),
          label: 'Pincode',
          controller: _pincode,
          hint: '6 digits',
          keyboardType: TextInputType.number,
          autofillHints: const [AutofillHints.postalCode],
          formatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
          onChanged: _onPincodeChanged,
          below: pin == null ? null : PincodeStatus(pincode: pin),
        ),
        _Field(
          fieldKey: const Key('address-house'),
          label: 'House / flat no., building',
          controller: _house,
          hint: 'e.g. 24-B, Shanti Apartments',
          autofillHints: const [AutofillHints.streetAddressLine1],
          capitalization: TextCapitalization.words,
        ),
        _Field(
          fieldKey: const Key('address-area'),
          label: 'Street, area, locality',
          controller: _area,
          hint: 'e.g. Street 20, Sector 11',
          autofillHints: const [AutofillHints.streetAddressLine2],
          capitalization: TextCapitalization.words,
          onChanged: (_) => setState(() {}),
          below: localities.isEmpty || _area.text.trim().isNotEmpty
              ? null
              : SizedBox(
                  height: 44,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: localities.length > 12 ? 12 : localities.length,
                    separatorBuilder: (_, _) => const SizedBox(width: Insets.sm),
                    itemBuilder: (_, i) => ActionChip(
                      label: Text(localities[i]),
                      onPressed: () => setState(() => _area.text = localities[i]),
                    ),
                  ),
                ),
        ),
        _Field(
          fieldKey: const Key('address-landmark'),
          label: 'Landmark',
          optional: true,
          controller: _landmark,
          hint: 'e.g. Near the water tank',
          capitalization: TextCapitalization.sentences,
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _Field(
                fieldKey: const Key('address-city'),
                label: 'City / district',
                controller: _city,
                autofillHints: const [AutofillHints.addressCity],
                capitalization: TextCapitalization.words,
              ),
            ),
            const SizedBox(width: Insets.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const _Label('State'),
                  DropdownButtonFormField<String>(
                    key: ValueKey('address-state-$_state'),
                    initialValue: _state.isEmpty ? null : _state,
                    isExpanded: true,
                    menuMaxHeight: 360,
                    hint: Text('Select state', style: TextStyle(color: c.text5)),
                    items: [
                      for (final s in states)
                        DropdownMenuItem(value: s, child: Text(s, overflow: TextOverflow.ellipsis)),
                    ],
                    onChanged: (v) => setState(() => _state = v ?? ''),
                  ),
                ],
              ),
            ),
          ],
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: Insets.md),
            child: Semantics(
              liveRegion: true,
              child: Text(
                _error!,
                key: const Key('address-error'),
                style: TextStyle(color: c.danger, fontSize: 13),
              ),
            ),
          ),
        const SizedBox(height: Insets.xs),
        Row(
          children: [
            if (widget.onCancel != null) ...[
              Expanded(
                child: SecondaryButton(label: 'Cancel', onPressed: _saving ? null : widget.onCancel),
              ),
              const SizedBox(width: Insets.md),
            ],
            Expanded(
              flex: 2,
              child: PrimaryButton(
                key: const Key('address-save'),
                label: _saving ? 'Saving…' : widget.saveLabel,
                loading: _saving,
                expand: true,
                onPressed: _save,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text, {this.optional = false});

  final String text;
  final bool optional;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text.rich(
        TextSpan(
          text: text,
          children: [
            if (optional)
              TextSpan(
                text: ' (optional)',
                style: TextStyle(color: c.text6, fontWeight: FontWeight.w400),
              ),
          ],
        ),
        style: TextStyle(color: c.text4, fontSize: 12, fontWeight: FontWeight.w600),
      ),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({
    required this.fieldKey,
    required this.label,
    required this.controller,
    this.hint,
    this.optional = false,
    this.keyboardType,
    this.autofillHints,
    this.formatters,
    this.capitalization = TextCapitalization.none,
    this.onChanged,
    this.below,
  });

  final Key fieldKey;
  final String label;
  final TextEditingController controller;
  final String? hint;
  final bool optional;
  final TextInputType? keyboardType;
  final List<String>? autofillHints;
  final List<TextInputFormatter>? formatters;
  final TextCapitalization capitalization;
  final ValueChanged<String>? onChanged;

  /// Shown right under the input (pincode status, suggestions).
  final Widget? below;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Label(label, optional: optional),
        TextField(
          key: fieldKey,
          controller: controller,
          keyboardType: keyboardType,
          autofillHints: autofillHints,
          inputFormatters: formatters,
          textCapitalization: capitalization,
          textInputAction: TextInputAction.next,
          onChanged: onChanged,
          decoration: InputDecoration(hintText: hint),
        ),
        if (below != null) ...[const SizedBox(height: Insets.sm), below!],
      ],
    ),
  );
}

/// One or two lines telling the user what the courier's pincode check found.
class PincodeStatus extends ConsumerWidget {
  const PincodeStatus({super.key, required this.pincode});

  final String pincode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!_sixDigits.hasMatch(pincode)) return const SizedBox.shrink();
    final c = context.colors;
    return ref
        .watch(pincodeInfoProvider(pincode))
        .when(
          loading: () => _row(
            SizedBox(
              width: 13,
              height: 13,
              child: CircularProgressIndicator(strokeWidth: 1.5, color: c.text5),
            ),
            'Checking $pincode with our courier partner…',
            c.text5,
          ),
          error: (_, _) => _row(
            Icon(Icons.warning_amber_rounded, size: 14, color: c.text4),
            "We couldn't check this pincode right now. You can still save the address.",
            c.text4,
          ),
          data: (info) {
            if (!info.found && !info.pickup) {
              return _row(
                Icon(Icons.warning_amber_rounded, size: 14, color: c.danger),
                "We couldn't find pincode $pincode. Please check it.",
                c.danger,
                alert: true,
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (info.found)
                  _row(
                    Icon(Icons.place_outlined, size: 14, color: c.text3),
                    [info.city, info.state].nonNulls.join(', '),
                    c.text3,
                  ),
                if (info.found) const SizedBox(height: 4),
                if (info.pickup)
                  _row(
                    Icon(Icons.check_rounded, size: 14, color: c.success),
                    'Courier pickup and delivery are available at $pincode.',
                    c.success,
                  )
                else
                  _row(
                    Icon(Icons.warning_amber_rounded, size: 14, color: c.followYellow),
                    "Couriers don't collect parcels from $pincode yet, so artwork can't be shipped from this address.",
                    c.followYellow,
                    alert: true,
                  ),
              ],
            );
          },
        );
  }

  Widget _row(Widget icon, String text, Color color, {bool alert = false}) => Semantics(
    liveRegion: alert,
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(padding: const EdgeInsets.only(top: 1), child: icon),
        const SizedBox(width: 6),
        Expanded(
          child: Text(text, style: TextStyle(color: color, fontSize: 12, height: 1.3)),
        ),
      ],
    ),
  );
}

/// An address shown line by line, with the courier check and the
/// "only you can see this" note (website `AddressSummary`).
class AddressSummary extends StatelessWidget {
  const AddressSummary({super.key, required this.address});

  final Address address;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final parts = AddressParts.split(address.addressLine);
    final rows = [
      ('Name', address.name),
      ('Phone', address.phone),
      ('House', parts.house),
      ('Area', parts.area),
      ('Landmark', parts.landmark),
      ('City', address.city),
      ('State', address.state),
      ('Pincode', address.pincode),
    ].where((r) => r.$2.isNotEmpty);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (label, value) in rows)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 84,
                  child: Text(label, style: TextStyle(color: c.text5, fontSize: 12)),
                ),
                Expanded(
                  child: Text(
                    value,
                    textAlign: TextAlign.right,
                    style: TextStyle(color: c.text2, fontSize: 14),
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: Insets.sm),
        PincodeStatus(pincode: address.pincode),
        const SizedBox(height: Insets.sm),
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
    );
  }
}
