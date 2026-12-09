/// A row of the `address_book` table (`/api/addresses`). Private: only its
/// owner and the courier ever see it.
class Address {
  const Address({
    required this.id,
    this.label = 'Home',
    required this.name,
    required this.phone,
    required this.addressLine,
    required this.city,
    required this.state,
    required this.pincode,
    this.country = 'India',
    this.isDefault = false,
  });

  final String id;
  final String label;
  final String name;
  final String phone;

  /// "house, area, Landmark: x" — see [AddressParts.split].
  final String addressLine;
  final String city;
  final String state;
  final String pincode;
  final String country;
  final bool isDefault;

  factory Address.fromJson(Map<String, dynamic> json) => Address(
    id: '${json['id'] ?? ''}',
    label: json['label'] as String? ?? 'Home',
    name: json['name'] as String? ?? '',
    phone: json['phone'] as String? ?? '',
    addressLine: json['address_line'] as String? ?? '',
    city: json['city'] as String? ?? '',
    state: json['state'] as String? ?? '',
    pincode: '${json['pincode'] ?? ''}',
    country: json['country'] as String? ?? 'India',
    isDefault: json['is_default'] == true,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'label': label,
    'name': name,
    'phone': phone,
    'address_line': addressLine,
    'city': city,
    'state': state,
    'pincode': pincode,
    'country': country,
    'is_default': isDefault,
  };

  /// The whole address on one line, for summaries (checkout, order rows).
  String get oneLine => [addressLine, city, '$state $pincode'.trim()].where((s) => s.isNotEmpty).join(', ');
}

/// The three parts kept inside [Address.addressLine].
class AddressParts {
  const AddressParts({this.house = '', this.area = '', this.landmark = ''});

  final String house, area, landmark;

  /// "12, Sector 11, Zone 1, Landmark: Near SBI" → house / area / landmark
  /// (same rule as the website's `splitLine`).
  factory AddressParts.split(String line) {
    final m = RegExp(r'^(.*?),?\s*Landmark:\s*(.+)$', caseSensitive: false, dotAll: true).firstMatch(line);
    final body = (m != null ? m.group(1)! : line).trim();
    final comma = body.indexOf(',');
    return AddressParts(
      house: comma == -1 ? body : body.substring(0, comma).trim(),
      area: comma == -1 ? '' : body.substring(comma + 1).trim(),
      landmark: m != null ? m.group(2)!.trim() : '',
    );
  }

  /// Joins the parts back into one `address_line`.
  String join() => [house, area, if (landmark.isNotEmpty) 'Landmark: $landmark'].where((s) => s.isNotEmpty).join(', ');
}

/// What the courier (Shiprocket) says about a pincode
/// (`GET /api/shiprocket/pincode`).
class PincodeInfo {
  const PincodeInfo({
    required this.pincode,
    required this.found,
    this.city,
    this.state,
    this.localities = const [],
    required this.pickup,
  });

  final String pincode;

  /// Whether the pincode exists.
  final bool found;
  final String? city;
  final String? state;
  final List<String> localities;

  /// Whether couriers collect parcels from this pincode.
  final bool pickup;

  factory PincodeInfo.fromJson(Map<String, dynamic> json) => PincodeInfo(
    pincode: '${json['pincode'] ?? ''}',
    found: json['found'] == true,
    city: json['city'] as String?,
    state: json['state'] as String?,
    localities: [
      for (final l in (json['localities'] as List<dynamic>? ?? const []))
        if (l is String) l,
    ],
    pickup: json['pickup'] == true,
  );
}

/// States and union territories offered in the address form (same list and
/// order as the website's `INDIAN_STATES`).
const indianStates = <String>[
  'Andhra Pradesh', 'Arunachal Pradesh', 'Assam', 'Bihar', 'Chhattisgarh', 'Goa', 'Gujarat',
  'Haryana', 'Himachal Pradesh', 'Jharkhand', 'Karnataka', 'Kerala', 'Madhya Pradesh',
  'Maharashtra', 'Manipur', 'Meghalaya', 'Mizoram', 'Nagaland', 'Odisha', 'Punjab', 'Rajasthan',
  'Sikkim', 'Tamil Nadu', 'Telangana', 'Tripura', 'Uttar Pradesh', 'Uttarakhand', 'West Bengal',
  'Delhi', 'Jammu & Kashmir', 'Ladakh', 'Chandigarh', 'Puducherry',
];
