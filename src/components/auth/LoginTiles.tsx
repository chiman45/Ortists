/* eslint-disable @next/next/no-img-element */

/**
 * The art wall beside the login form. One image (public/login-image/
 * login-tiles.webp) holds every tile; each tile is a copy of it clipped to its
 * own rectangle, with a gap laid exactly over each seam so no join shows.
 * The image is scaled like cover, anchored top left, so the first column
 * always sits next to the form.
 */

// 2x upscale of the 1266 x 1024 original, sharpened, so it holds up on retina
const SRC = "/login-image/login-tiles.webp";
const W = 1266, H = 1024;   // coordinates below are in the original's px
const GAP = 5;              // half the gutter, in px, on every inner edge

// One even grid over the whole wall: four columns, four rows. Every row line
// sits on a seam somewhere (163, 486–490, 800–802), so it also covers it
// where it runs, and splits the taller pictures into tiles of their own.
const ROWS = [164, 488, 801];
const COLUMNS: { x: [number, number]; ys: number[] }[] = [
  { x: [13, 300],   ys: [10, ...ROWS, 1024] },
  { x: [300, 620],  ys: [10, ...ROWS, 1024] },
  { x: [620, 935],  ys: [0, ...ROWS, 1024] },
  { x: [935, 1262], ys: [0, ...ROWS, 1024] },
];

const TILES = COLUMNS.flatMap(({ x: [x1, x2], ys }, c) =>
  ys.slice(0, -1).map((y1, r) => ({ x1, x2, y1, y2: ys[r + 1], c, r })),
);

// inset() edge: a share of the image, plus the half gutter on inner edges
const edge = (px: number, of: number, inner: boolean) =>
  `calc(${((px / of) * 100).toFixed(3)}% + ${inner ? GAP : 0}px)`;

export default function LoginTiles() {
  return (
    <div aria-hidden className="absolute inset-0 overflow-hidden" style={{ containerType: "size" }}>
      <style>{`
        @keyframes tile-in {
          from { opacity: 0; transform: scale(1.015); filter: blur(8px); }
          to   { opacity: 1; transform: none; filter: none; }
        }
        .tile-in { animation: tile-in 0.9s cubic-bezier(0.2, 0.7, 0.2, 1) both; }
        @media (prefers-reduced-motion: reduce) { .tile-in { animation: none; } }
      `}</style>
      <div className="absolute top-0 left-0"
        style={{ width: `max(100cqw, calc(100cqh * ${W / H}))`, aspectRatio: `${W} / ${H}` }}>
        {TILES.map(t => (
          <img key={`${t.c}-${t.r}`} src={SRC} alt="" width={W * 2} height={H * 2} decoding="async" draggable={false}
            className="tile-in absolute inset-0 w-full h-full select-none"
            style={{
              clipPath: `inset(${edge(t.y1, H, t.y1 > 10)} ${edge(W - t.x2, W, t.x2 < 1262)} ${edge(H - t.y2, H, t.y2 < H)} ${edge(t.x1, W, t.x1 > 13)} round var(--radius-card))`,
              transformOrigin: `${((t.x1 + t.x2) / 2 / W) * 100}% ${((t.y1 + t.y2) / 2 / H) * 100}%`,
              // Tiles arrive column by column, top to bottom
              animationDelay: `${120 + t.c * 90 + t.r * 70}ms`,
            }} />
        ))}
      </div>
    </div>
  );
}
