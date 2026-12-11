/**
 * Public-domain paintings used on the landing page.
 * Source: The Metropolitan Museum of Art, Open Access (CC0). Each file in
 * /public/art is resized to 560px on the long edge (about 60 KB).
 */
export type Painting = {
  id: number;
  src: string;
  w: number;
  h: number;
  artist: string;
  title: string;
  date: string;
  url: string;
};

export const PAINTINGS: Painting[] = [
  { id: 435641, src: "/art/met-435641.jpg", w: 455, h: 560, artist: "Giovanni Bellini", title: "Madonna and Child", date: "late 1480s", url: "https://www.metmuseum.org/art/collection/search/435641" },
  { id: 437372, src: "/art/met-437372.jpg", w: 429, h: 560, artist: "Raphael", title: "Madonna and Child Enthroned with Saints", date: "ca. 1504", url: "https://www.metmuseum.org/art/collection/search/437372" },
  { id: 436101, src: "/art/met-436101.jpg", w: 430, h: 560, artist: "Gerard David", title: "The Rest on the Flight into Egypt", date: "ca. 1512–15", url: "https://www.metmuseum.org/art/collection/search/436101" },
  { id: 435896, src: "/art/met-435896.jpg", w: 408, h: 560, artist: "Petrus Christus", title: "Portrait of a Carthusian", date: "1446", url: "https://www.metmuseum.org/art/collection/search/435896" },
  { id: 435802, src: "/art/met-435802.jpg", w: 439, h: 560, artist: "Bronzino", title: "Portrait of a Young Man", date: "1530s", url: "https://www.metmuseum.org/art/collection/search/435802" },
  { id: 436896, src: "/art/met-436896.jpg", w: 371, h: 560, artist: "Fra Filippo Lippi", title: "Portrait of a Woman with a Man at a Casement", date: "ca. 1440", url: "https://www.metmuseum.org/art/collection/search/436896" },
  { id: 437869, src: "/art/met-437869.jpg", w: 483, h: 560, artist: "Velázquez", title: "Juan de Pareja", date: "1650", url: "https://www.metmuseum.org/art/collection/search/437869" },
  { id: 437487, src: "/art/met-437487.jpg", w: 433, h: 560, artist: "Rogier van der Weyden", title: "Francesco d'Este", date: "ca. 1460", url: "https://www.metmuseum.org/art/collection/search/437487" },
  { id: 435844, src: "/art/met-435844.jpg", w: 560, h: 434, artist: "Caravaggio", title: "The Musicians", date: "1597", url: "https://www.metmuseum.org/art/collection/search/435844" },
  { id: 436918, src: "/art/met-436918.jpg", w: 560, h: 468, artist: "Lorenzo Lotto", title: "Venus and Cupid", date: "1520s", url: "https://www.metmuseum.org/art/collection/search/436918" },
  { id: 437394, src: "/art/met-437394.jpg", w: 531, h: 560, artist: "Rembrandt", title: "Aristotle with a Bust of Homer", date: "1653", url: "https://www.metmuseum.org/art/collection/search/437394" },
  { id: 436658, src: "/art/met-436658.jpg", w: 430, h: 560, artist: "Hans Holbein the Younger", title: "Hermann von Wedigh III", date: "1532", url: "https://www.metmuseum.org/art/collection/search/436658" },
  { id: 436573, src: "/art/met-436573.jpg", w: 420, h: 560, artist: "El Greco", title: "Cardinal Fernando Niño de Guevara", date: "ca. 1600", url: "https://www.metmuseum.org/art/collection/search/436573" },
  { id: 436575, src: "/art/met-436575.jpg", w: 497, h: 560, artist: "El Greco", title: "View of Toledo", date: "ca. 1599–1600", url: "https://www.metmuseum.org/art/collection/search/436575" },
  { id: 437261, src: "/art/met-437261.jpg", w: 560, h: 414, artist: "Joachim Patinir", title: "The Penitence of Saint Jerome", date: "ca. 1515", url: "https://www.metmuseum.org/art/collection/search/437261" },
  { id: 437490, src: "/art/met-437490.jpg", w: 350, h: 560, artist: "Hans Memling", title: "The Annunciation", date: "ca. 1465–70", url: "https://www.metmuseum.org/art/collection/search/437490" },
  { id: 437826, src: "/art/met-437826.jpg", w: 560, h: 452, artist: "Titian", title: "Venus and Adonis", date: "1550s", url: "https://www.metmuseum.org/art/collection/search/437826" },
  { id: 437891, src: "/art/met-437891.jpg", w: 436, h: 560, artist: "Paolo Veronese", title: "Mars and Venus United by Love", date: "1570s", url: "https://www.metmuseum.org/art/collection/search/437891" },
  { id: 436037, src: "/art/met-436037.jpg", w: 399, h: 560, artist: "Lucas Cranach the Elder", title: "The Judgment of Paris", date: "ca. 1528", url: "https://www.metmuseum.org/art/collection/search/436037" },
  { id: 435809, src: "/art/met-435809.jpg", w: 560, h: 412, artist: "Pieter Bruegel the Elder", title: "The Harvesters", date: "1565", url: "https://www.metmuseum.org/art/collection/search/435809" },
  { id: 437283, src: "/art/met-437283.jpg", w: 560, h: 252, artist: "Piero di Cosimo", title: "A Hunting Scene", date: "ca. 1494–1500", url: "https://www.metmuseum.org/art/collection/search/437283" },
  { id: 827660, src: "/art/met-827660.jpg", w: 409, h: 560, artist: "Clara Peeters", title: "A Bouquet of Flowers", date: "ca. 1612", url: "https://www.metmuseum.org/art/collection/search/827660" },
  { id: 437971, src: "/art/met-437971.jpg", w: 456, h: 560, artist: "Francisco de Zurbarán", title: "The Young Virgin", date: "ca. 1632–33", url: "https://www.metmuseum.org/art/collection/search/437971" },
  { id: 436838, src: "/art/met-436838.jpg", w: 560, h: 463, artist: "Georges de La Tour", title: "The Fortune-Teller", date: "probably 1630s", url: "https://www.metmuseum.org/art/collection/search/436838" },
];

const byId = (id: number) => PAINTINGS.find(p => p.id === id)!;

/** Hero wall, in hanging order. */
export const WALL = [435802, 435844, 437490, 436575, 827660, 437394, 436896, 437261, 437869, 436037, 435809, 437487, 436658, 437826, 437971, 436918].map(byId);

/** Scroll stack: artists who were once outsiders, assistants or overlooked. */
export const STACK = [437869, 827660, 435809, 437394, 436838].map(byId);

/** One painting per feature tile. */
export const FEATURE = {
  feed:    byId(436838),
  hire:    byId(436658),
  gallery: byId(437891),
  profile: byId(435896),
};
