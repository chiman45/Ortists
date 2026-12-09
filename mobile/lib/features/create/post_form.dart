import 'dart:convert';

import '../../core/auth/auth_user.dart';

/// Option lists and the request body for a new post — a mirror of the
/// website's `src/components/create/CreatePostModal.tsx`. Keep both in step.

/// "Other" lets artists describe work the preset lists miss; their own words
/// replace the literal "Other" when the post is saved.
const otherOption = 'Other';

const artworkTypes = [
  'Portrait', 'Landscape', 'Still Life', 'Character Art', 'Concept Art', 'Illustration', //
  'Fine Art', 'Abstract Art', 'Decorative Art', 'Mural', 'Mixed Media', otherOption,
];

const mediums = ['Physical', 'Digital', otherOption];

const physicalTechniques = [
  'Oil', 'Acrylic', 'Watercolor', 'Charcoal', 'Ink', 'Pencil', //
  'Pastel', 'Gouache', 'Mixed Media', 'Sculpture', otherOption,
];

const digitalTechniques = [
  'Digital Painting',
  'Digital Illustration',
  '3D',
  'Vector',
  'Pixel Art',
  'Digital Collage',
  otherOption,
];

const artStyles = [
  'Realistic', 'Photorealistic', 'Semi-Realistic', 'Stylized', 'Abstract', 'Impressionistic', //
  'Expressionistic', 'Minimalist', 'Surreal', 'Conceptual', 'Cartoon', 'Contemporary', //
  'Pop Art', 'Geometric', 'Line Art', 'Folk / Naïve', otherOption,
];

const visibilities = ['Public', 'Followers', 'Private'];

const maxPhotos = 10, maxArtworkTypes = 3, maxStyles = 2, maxTitleLength = 80;

/// Category used when the artist picks no artwork type.
const defaultCategory = 'General';

/// For-sale posts are stored with this category prefix.
const galleryPrefix = 'gallery:';

/// Ortists adds 30% on top of the artist's price (`src/lib/pricing.ts`).
const platformFeeRate = 0.30;

/// What a buyer pays for an artwork the artist priced at [artistPrice].
int buyerPrice(int artistPrice) => (artistPrice * (1 + platformFeeRate)).round();

/// 130000 → "1,30,000" (Indian digit grouping, like the website's `en-IN`).
String formatInr(int amount) {
  final s = amount.toString();
  if (s.length <= 3) return s;
  final head = s.substring(0, s.length - 3);
  final groups = <String>[];
  for (var end = head.length; end > 0; end -= 2) {
    groups.insert(0, head.substring(end - 2 < 0 ? 0 : end - 2, end));
  }
  return '${groups.join(',')},${s.substring(s.length - 3)}';
}

/// Splits a stored price such as "₹12000" or "$80" into symbol and digits.
({String symbol, String amount}) splitPrice(String? raw) {
  final m = RegExp(r'^([^\d.]*)\s*([\d,]+(?:\.\d+)?)').firstMatch((raw ?? '').trim());
  if (m == null) return (symbol: '₹', amount: '');
  final symbol = m.group(1)!.trim();
  return (symbol: symbol.isEmpty ? '₹' : symbol, amount: m.group(2)!.replaceAll(',', '').split('.').first);
}

/// Swaps an "Other" pick for the artist's own words (dropped when left blank).
List<String> swapOther(List<String> picked, String custom) => [
  for (final v in picked)
    if (v != otherOption) v else if (custom.trim().isNotEmpty) custom.trim(),
];

/// The `description` column. For-sale posts with a price or size keep them
/// inside it as JSON: `{"_price":"₹12000","_dimensions":"24x36 in","_desc":"…"}`.
/// Returns null when there is nothing to store.
String? buildDescription({
  required bool forSale,
  required String text,
  String price = '',
  String dimensions = '',
  String symbol = '₹',
}) {
  final p = price.trim(), d = dimensions.trim();
  if (forSale && (p.isNotEmpty || d.isNotEmpty)) {
    return jsonEncode({
      '_price': ?(p.isEmpty ? null : '$symbol$p'),
      '_dimensions': ?(d.isEmpty ? null : d),
      '_desc': text,
    });
  }
  return text.isEmpty ? null : text;
}

/// The `category` column: the first artwork type, prefixed for gallery posts.
String buildCategory({required bool forSale, String? type}) {
  final t = (type ?? '').trim().isEmpty ? defaultCategory : type!.trim();
  return forSale ? '$galleryPrefix$t' : t;
}

/// The body of `POST /api/posts`, field for field what the website sends.
Map<String, dynamic> buildPostBody({
  required AuthUser author,
  required List<String> imageUrls,
  required bool forSale,
  required String title,
  required String description,
  String price = '',
  String dimensions = '',
  List<String> types = const [],
  String typeOther = '',
  String medium = '',
  String technique = '',
  String techniqueOther = '',
  List<String> styles = const [],
  String styleOther = '',
  String location = '',
  String visibility = 'Public',
  bool allowComments = true,
  bool allowDownloads = false,
}) {
  final finalTypes = swapOther(types, typeOther);
  final finalStyles = swapOther(styles, styleOther);
  final finalTechnique = (technique == otherOption ? techniqueOther : technique).trim();
  final username = (author.username ?? '').isNotEmpty
      ? author.username!
      : author.id.substring(0, author.id.length < 12 ? author.id.length : 12);

  // Portfolio posts may skip the title: the caption doubles as one
  var finalTitle = title.trim();
  if (finalTitle.isEmpty && !forSale) finalTitle = description.trim();
  if (finalTitle.length > maxTitleLength) finalTitle = finalTitle.substring(0, maxTitleLength);

  return {
    'user_id': author.id,
    'author_name': author.name.isNotEmpty ? author.name : (author.username ?? 'Artist'),
    'author_username': username,
    'author_avatar': ?author.imageUrl,
    'title': finalTitle.isEmpty ? 'Untitled' : finalTitle,
    'description': ?buildDescription(
      forSale: forSale,
      text: description,
      price: price,
      dimensions: dimensions,
    ),
    // Cover first, then the other photos — stored as a JSON array string
    'image_url': jsonEncode(imageUrls),
    'category': buildCategory(forSale: forSale, type: finalTypes.firstOrNull),
    'tags': finalTypes,
    'medium': ?(finalTechnique.isNotEmpty ? '$medium · $finalTechnique' : (medium.isEmpty ? null : medium)),
    'style': ?(finalStyles.isEmpty ? null : finalStyles.join(', ')),
    'location': ?(location.trim().isEmpty ? null : location.trim()),
    'visibility': visibility,
    'allow_comments': allowComments,
    'allow_downloads': forSale ? false : allowDownloads,
  };
}
