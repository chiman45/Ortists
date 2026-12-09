import 'dart:convert';

import '../../../data/models/post.dart';

// Buyer prices — a port of the website's `src/lib/pricing.ts`.
//
// Ortists adds a 30% platform fee on top of the price the artist sets, and
// buyers only ever see the combined figure. Artist sets ₹1,000 → buyer sees
// ₹1,300. These helpers are for *display*; the amount charged always comes
// from the server.

const platformFeeRate = 0.30;

/// Buyer-facing amount for an artist-set price.
int withPlatformFee(num artistPrice) => (artistPrice * (1 + platformFeeRate)).round();

final _priceRe = RegExp(r'^([^\d.]*)\s*([\d,]+(?:\.\d+)?)');
final _rupeeRe = RegExp(r'^\s*(₹|rs\.?|inr)?\s*\d', caseSensitive: false);

({String symbol, double amount})? _split(String? raw) {
  if (raw == null) return null;
  final m = _priceRe.firstMatch(raw.trim());
  if (m == null) return null;
  final amount = double.tryParse(m.group(2)!.replaceAll(',', ''));
  if (amount == null || !(amount > 0)) return null;
  final symbol = m.group(1)!.trim();
  return (symbol: symbol.isEmpty ? '₹' : symbol, amount: amount);
}

/// "₹1000" (the artist's stored price) → "₹1,300" (what the buyer sees), or
/// null when the price can't be read.
String? buyerPriceLabel(String? artistPrice) {
  final p = _split(artistPrice);
  return p == null ? null : '${p.symbol}${groupIndian(withPlatformFee(p.amount))}';
}

/// Buyer-facing number from a stored "₹1000"-style price.
int? buyerPriceAmount(String? artistPrice) {
  final p = _split(artistPrice);
  return p == null ? null : withPlatformFee(p.amount);
}

/// Online payment is taken in rupees only.
bool isRupeePrice(String? artistPrice) => artistPrice != null && _rupeeRe.hasMatch(artistPrice);

/// 1234567 → "12,34,567" (Indian grouping, like `toLocaleString("en-IN")`).
String groupIndian(int n) {
  final digits = n.abs().toString();
  if (digits.length <= 3) return n < 0 ? '-$digits' : digits;
  final last3 = digits.substring(digits.length - 3);
  var rest = digits.substring(0, digits.length - 3);
  final parts = <String>[];
  while (rest.length > 2) {
    parts.insert(0, rest.substring(rest.length - 2));
    rest = rest.substring(0, rest.length - 2);
  }
  if (rest.isNotEmpty) parts.insert(0, rest);
  return '${n < 0 ? '-' : ''}${parts.join(',')},$last3';
}

/// Paise from the API → "₹12,000" (or "₹12,000.5" when there are paise).
String rupees(int paise) {
  final whole = groupIndian(paise ~/ 100);
  final frac = paise.abs() % 100;
  if (frac == 0) return '₹$whole';
  final f = frac.toString().padLeft(2, '0').replaceFirst(RegExp(r'0$'), '');
  return '₹$whole.$f';
}

/// The cover image of a post. `image_url` is a plain URL, or a JSON array of
/// URLs for multi-image posts (website `parseImageUrls`).
String coverImage(Post post) {
  final raw = post.imageUrl.trim();
  if (raw.startsWith('[')) {
    try {
      final list = jsonDecode(raw);
      if (list is List) {
        for (final u in list) {
          if (u is String && u.isNotEmpty) return u;
        }
        return '';
      }
    } on FormatException {
      // not JSON after all: treat as a plain URL
    }
  }
  return raw;
}

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/// "4 Jan 2026".
String shortDate(DateTime d) => '${d.day} ${_months[d.month - 1]} ${d.year}';
