import '../../data/models/profile.dart';

/// Art categories on the Hire tab — the same list as the website's
/// `src/app/hiring/page.tsx`.
const mainCategories = [
  'Fine Arts',
  'Digital Arts',
  'Sculpture',
  'Tribal & Indigenous Arts',
  'Wood Arts',
  'Printmaking',
  'Resin Arts',
  'Print Art',
];

const subcategories = <String, List<String>>{
  'Fine Arts': [
    'Painting', 'Drawing', 'Sketching', 'Illustration', 'Watercolor', //
    'Oil Painting', 'Acrylic Painting', 'Gouache', 'Ink Art', 'Pastel Art',
    'Charcoal Art', 'Portrait Art', 'Landscape Art', 'Abstract Art',
    'Contemporary Art', 'Realism', 'Hyperrealism', 'Surrealism',
    'Expressionism', 'Figurative Art', 'Miniature Art', 'Religious Art',
    'Conceptual Art', 'Mixed Media Art', 'Mural Art', 'Fresco Art',
    'Encaustic', 'Botanical Art', 'Fashion Illustration',
  ],
  'Digital Arts': [
    'Digital Painting', 'Digital Illustration', 'Matte Painting', //
    'AI Art', 'NFT Art', 'Pixel Art', '3D Art', 'Motion Graphics',
    'UI / UX Design', 'Game Art', 'Concept Art', 'Character Design',
    'Environment Design', 'Creature Design', 'Storyboard',
  ],
  'Sculpture': [
    'Clay Sculpture', 'Bronze Casting', 'Stone Carving', //
    'Ceramic', 'Glasswork', 'Metal Art', 'Mixed Media Sculpture',
    'Installation Art', 'Paper Sculpture', 'Wire Art',
  ],
  'Tribal & Indigenous Arts': [
    'Madhubani', 'Pattachitra', 'Gond Art', 'Warli Art', 'Tanjore Painting', //
    'Folk Painting', 'Tribal Textile', 'Indigenous Weaving', 'Kalamkari',
    'Phad Painting', 'Dokra', 'Cave Art Style',
  ],
  'Wood Arts': [
    'Wood Carving', 'Wood Burning', 'Marquetry', 'Wood Sculpture', //
    'Woodblock Print', 'Intarsia', 'Relief Carving', 'Whittling',
  ],
  'Printmaking': [
    'Screen Printing', 'Etching', 'Lithography', 'Linocut', //
    'Woodblock', 'Relief Printing', 'Monoprint', 'Risograph',
    'Drypoint', 'Aquatint',
  ],
  'Resin Arts': [
    'Resin Pouring', 'Epoxy Art', 'Resin Jewelry', '3D Resin Casting', //
    'Resin Geode', 'Ocean Pour', 'Resin Coasters', 'UV Resin',
  ],
  'Print Art': [
    'Fine Art Print', 'Photography Print', 'Digital Print', //
    'Archival Print', 'Limited Edition Print', 'Poster Art',
    'Giclée', 'Cyanotype',
  ],
};

/// An artist's tags ("Painting, Murals" → ["painting", "murals"]).
List<String> _tags(Profile a) =>
    (a.tag ?? '').split(',').map((t) => t.trim().toLowerCase()).where((t) => t.isNotEmpty).toList();

/// Whether [a] matches the Hire tab's search box and category chips
/// (same rules as the website; [category] / [subcategory] null = any).
bool matchesArtist(Profile a, {String search = '', String? category, String? subcategory}) {
  final tags = _tags(a);
  final bio = (a.bio ?? '').toLowerCase();
  final term = search.trim().toLowerCase();

  if (term.isNotEmpty &&
      !(a.displayName ?? '').toLowerCase().contains(term) &&
      !(a.username ?? '').toLowerCase().contains(term) &&
      !tags.join(' ').contains(term) &&
      !bio.contains(term) &&
      !(a.location ?? '').toLowerCase().contains(term)) {
    return false;
  }

  if (category != null) {
    final cat = category.toLowerCase();
    final subs = (subcategories[category] ?? const []).map((s) => s.toLowerCase()).toList();
    final inCategory = tags.any(
      (t) => t.contains(cat) || cat.contains(t) || subs.any((s) => t.contains(s) || s.contains(t)),
    );
    if (!inCategory) return false;
  }

  if (subcategory != null) {
    final sub = subcategory.toLowerCase();
    if (!tags.any((t) => t.contains(sub) || sub.contains(t)) && !bio.contains(sub)) return false;
  }

  return true;
}
