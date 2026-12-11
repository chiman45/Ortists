# Ortists design rules

Ortists is a gallery for living artists. The interface is the wall and the
lighting. The art is the colour. If a choice makes the UI louder than the
work, it is the wrong choice.

## Type

- **Archivo** for everything: headings, body, buttons, labels. One family keeps
  every page consistent. Its width axis gives museum-label caps without a
  second font.
- **Newsreader, light (300)**, is the one serif. Upright only for the landing
  title ("Made by Living Hands"). Italic for one phrase inside a display
  headline, like a curator's emphasis: "have one *made for you*". Never in
  body text, buttons, or UI.
- Both load through `next/font` in `src/app/layout.tsx` (self-hosted, no
  request to Google).

| Class        | Size                     | Use                                      |
|--------------|--------------------------|------------------------------------------|
| `t-display`  | 44 to 124px              | One per page at most: the big statement  |
| `t-h1`       | 34 to 64px               | Page and section headlines               |
| `t-h2`       | 26 to 40px               | Tile and block titles                    |
| `t-h3`       | 20px                     | Small headings                           |
| `t-lead`     | 17 to 19px               | Intro paragraph under a headline         |
| `t-body`     | 15px                     | Running text                             |
| `t-small`    | 13px                     | UI text, buttons, captions               |
| `t-label`    | 11px expanded caps       | Section indices and wall labels only     |
| `t-serif`    | inherits size            | The one italic phrase (Newsreader 300)   |

Don't invent new sizes with `text-[17px]`. Pick one of the above.

## Colour

- **Neutrals** come from the theme tokens in `globals.css` (`--bg`, `--text-1`
  to `--text-6`, `--border`). All six themes only shift these.
- **Gilt is the one accent** (`--accent`, `#C8A15F` on dark and `#7E5E26` on
  light). It means "acquire": Buy now, Hire an artist, the price moment, and
  the frames on the landing wall. Nothing else takes it, not Follow, not likes,
  not links.
- Red (`--danger`) and green (`--positive`) only report state (errors, done).
- The landing page and public pages are always dark, so they use literal hex
  values (`#0E0D0C` wall, `#EFE9DE` ink, `#C8A15F` gilt).

## Layout and spacing

- 12-column grid, max width 1440px, gutter `--gutter` (20 to 56px).
- Spacing steps of 4px: 4, 8, 12, 16, 24, 32, 48, 64, 96. Sections use
  `--section-y` (96 to 176px) top and bottom.
- Corners: `--radius-art` (2px) for artwork, frames and image tiles, because
  paintings have square corners. `--radius-ui` (10px) for buttons, inputs,
  menus and chips. `--radius-card` (14px) for cards, panels and modals.
  Pills stay fully round. Nothing else; Tailwind's `rounded-*` steps are
  mapped onto these in `globals.css`.
- The artwork page shows the image at its own size: the box is the image,
  no mat or padding around it.
- Artwork is never cropped where it's the subject (detail page, tiles). Hang it
  on a panel and let it keep its shape.

## Motion

- Native scroll always. Scroll effects only read the scroll position
  (`useScrollProgress`). They never take it over.
- Landing hero: our own scene (`public/art/hero-scene.jpg`, a gilt frame on a
  lit wall with blurred visitors). A public-domain painting is hung inside the
  frame, locked to it at every screen size. Clicking a small greyscale work
  hangs it in the frame instead.
- `prefers-reduced-motion` settles the tiles.

## Images

- No stock or AI room scenes, no made-up artists, no made-up numbers.
- Landing paintings are well-known public-domain works from The Met Open
  Access (CC0) and Wikimedia Commons, resized to 640px or less (60 to 140 KB
  each) in `public/art`. No nudity on public pages. Details and the holding
  museum for each are in `src/lib/landingArt.ts`; the footer credits sources.
