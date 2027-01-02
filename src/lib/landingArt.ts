/**
 * Public-domain paintings used on the landing page. All are well-known works,
 * and none show nudity. Files in /public/art are resized to 640px or less on
 * the long edge (about 60 to 140 KB each).
 *
 * Sources: The Metropolitan Museum of Art Open Access (CC0), and Wikimedia
 * Commons reproductions of public-domain paintings (the museum that holds
 * each one is in `museum`).
 */
export type Painting = {
  key: string;
  src: string;
  w: number;
  h: number;
  artist: string;
  title: string;
  date: string;
  museum: string;
  url: string;
  /** One short, true line about the work, shown on hover in the hero. */
  note?: string;
};

const met = (id: number, w: number, h: number, artist: string, title: string, date: string): Painting => ({
  key: `met-${id}`, src: `/art/met-${id}.jpg`, w, h, artist, title, date,
  museum: "The Metropolitan Museum of Art", url: `https://www.metmuseum.org/art/collection/search/${id}`,
});
const wiki = (name: string, file: string, w: number, h: number, artist: string, title: string, date: string, museum: string): Painting => ({
  key: `wiki-${name}`, src: `/art/wiki-${name}.jpg`, w, h, artist, title, date, museum,
  url: `https://commons.wikimedia.org/wiki/File:${file}`,
});

export const ART = {
  pearl:       wiki("pearl", "1665_Girl_with_a_Pearl_Earring.jpg", 540, 640, "Johannes Vermeer", "Girl with a Pearl Earring", "ca. 1665", "Mauritshuis, The Hague"),
  monaLisa:    wiki("monalisa", "Mona_Lisa,_by_Leonardo_da_Vinci,_from_C2RMF_retouched.jpg", 429, 640, "Leonardo da Vinci", "Mona Lisa", "ca. 1503–19", "Musée du Louvre, Paris"),
  milkmaid:    wiki("milkmaid", "Johannes_Vermeer_-_Het_melkmeisje_-_Google_Art_Project.jpg", 571, 640, "Johannes Vermeer", "The Milkmaid", "ca. 1658", "Rijksmuseum, Amsterdam"),
  arnolfini:   wiki("arnolfini", "Van_Eyck_-_Arnolfini_Portrait.jpg", 468, 640, "Jan van Eyck", "The Arnolfini Portrait", "1434", "National Gallery, London"),
  cavalier:    wiki("cavalier", "Frans_Hals_–_The_Laughing_Cavalier.jpg", 524, 640, "Frans Hals", "The Laughing Cavalier", "1624", "The Wallace Collection, London"),
  castiglione: wiki("castiglione", "Baldassare_Castiglione,_by_Raffaello_Sanzio,_from_C2RMF_retouched.jpg", 514, 640, "Raphael", "Portrait of Baldassare Castiglione", "ca. 1514–15", "Musée du Louvre, Paris"),
  nightWatch:  wiki("nightwatch", "The_Night_Watch_-_HD.jpg", 640, 536, "Rembrandt", "The Night Watch", "1642", "Rijksmuseum, Amsterdam"),
  starryNight: wiki("starrynight", "Van_Gogh_-_Starry_Night_-_Google_Art_Project.jpg", 640, 506, "Vincent van Gogh", "The Starry Night", "1889", "The Museum of Modern Art, New York"),
  scream:      wiki("scream", "Edvard_Munch,_1893,_The_Scream,_oil,_tempera_and_pastel_on_cardboard,_91_x_73_cm,_National_Gallery_of_Norway.jpg", 516, 640, "Edvard Munch", "The Scream", "1893", "National Museum, Oslo"),
  kiss:        wiki("kiss", "The_Kiss_-_Gustav_Klimt_-_Google_Cultural_Institute.jpg", 638, 640, "Gustav Klimt", "The Kiss", "1907–08", "Belvedere, Vienna"),
  ermine:      wiki("ermine", "Lady_with_an_Ermine_-_Leonardo_da_Vinci_-_Google_Art_Project.jpg", 476, 640, "Leonardo da Vinci", "Lady with an Ermine", "ca. 1489–91", "Czartoryski Museum, Kraków"),
  meninas:     wiki("meninas", "Las_Meninas,_by_Diego_Velázquez,_from_Prado_in_Google_Earth.jpg", 556, 640, "Diego Velázquez", "Las Meninas", "1656", "Museo del Prado, Madrid"),
  vanGogh1889: wiki("vangogh1889", "Vincent_van_Gogh_-_Self-Portrait_-_Google_Art_Project_(454045).jpg", 506, 640, "Vincent van Gogh", "Self-Portrait", "1889", "Musée d'Orsay, Paris"),
  parasol:     wiki("parasol", "Claude_Monet_-_Woman_with_a_Parasol_-_Madame_Monet_and_Her_Son_-_Google_Art_Project.jpg", 515, 640, "Claude Monet", "Woman with a Parasol", "1875", "National Gallery of Art, Washington"),
  durer:       wiki("durer", "Albrecht_Dürer_-_1500_self-portrait_(High_resolution_and_detail).jpg", 463, 640, "Albrecht Dürer", "Self-Portrait", "1500", "Alte Pinakothek, Munich"),

  vanGoghHat:  met(436532, 514, 640, "Vincent van Gogh", "Self-Portrait with a Straw Hat", "1887"),
  rembrandt:   met(437397, 527, 640, "Rembrandt", "Self-Portrait", "1660"),
  pareja:      met(437869, 483, 560, "Velázquez", "Juan de Pareja", "1650"),
  cypresses:   met(436535, 640, 509, "Vincent van Gogh", "Wheat Field with Cypresses", "1889"),
  waterJug:    met(437881, 569, 640, "Johannes Vermeer", "Young Woman with a Water Pitcher", "ca. 1662"),
  aristotle:   met(437394, 531, 560, "Rembrandt", "Aristotle with a Bust of Homer", "1653"),
  toledo:      met(436575, 497, 560, "El Greco", "View of Toledo", "ca. 1599–1600"),
  harvesters:  met(435809, 560, 412, "Pieter Bruegel the Elder", "The Harvesters", "1565"),
  cardPlayers: met(435868, 640, 509, "Paul Cézanne", "The Card Players", "1890–92"),
  greatWave:   met(45434, 640, 430, "Katsushika Hokusai", "The Great Wave", "ca. 1830–32"),
  sunflowers:  met(436524, 640, 452, "Vincent van Gogh", "Sunflowers", "1887"),
};

/** Hero hall: three walls of three, shown in turn. Left, centre, right. */
export const HALL_SETS: [Painting, Painting, Painting][] = [
  [ART.pearl, ART.monaLisa, ART.milkmaid],
  [ART.vanGoghHat, ART.rembrandt, ART.pareja],
  [ART.cavalier, ART.arnolfini, ART.castiglione],
];

/** The paintings on the side walls of the hall, seen at an angle. */
export const HALL_SIDES = { left: ART.cardPlayers, right: ART.harvesters };

/**
 * Scroll stack: artists who went unrecognised for a long time. Van Gogh sold
 * almost nothing in his life, Vermeer was largely forgotten for two centuries,
 * Rembrandt went bankrupt, and El Greco was dismissed until the 1900s.
 */
export const STACK = [ART.cypresses, ART.waterJug, ART.aristotle, ART.toledo];

/** One painting per feature tile. The Night Watch was a commission. */
export const FEATURE = {
  hire:    ART.nightWatch,
  feed:    ART.greatWave,
  gallery: ART.sunflowers,
  profile: ART.durer,
};

const withNote = (p: Painting, note: string): Painting => ({ ...p, note });

/** Scene hero: the collection beside the frame; hovering one hangs it. */
export const HERO_PAINTINGS = [
  withNote(ART.pearl, "Not a portrait: a tronie, Dutch for a study of a face in costume."),
  withNote(ART.monaLisa, "Stolen from the Louvre in 1911 and missing for two years."),
  withNote(ART.starryNight, "Painted by day, from memory of the view from his asylum window."),
  withNote(ART.scream, "Munch made four versions, two in paint and two in pastel."),
  withNote(ART.kiss, "Real gold leaf is laid into the paint."),
  withNote(ART.ermine, "One of only four portraits of women Leonardo painted."),
  withNote(ART.vanGogh1889, "One of his last self-portraits, made at Saint-Rémy."),
  withNote(ART.meninas, "Velázquez put himself in it, brush in hand, at the left."),
  withNote(ART.parasol, "Monet's wife Camille and their son Jean, painted outdoors."),
  withNote(ART.milkmaid, "X-rays show Vermeer painted over a map on the back wall."),
];
