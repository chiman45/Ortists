/* eslint-disable @next/next/no-img-element */
import type { Painting } from "@/lib/landingArt";

/**
 * A lit gallery wall that drifts left to right. Pure CSS: one transform
 * animation on the track, no canvas, no 3D. Hover or keyboard focus holds it
 * still so the wall labels can be read.
 */

type FrameKind = "gilt" | "black" | "walnut";
const FRAME_ORDER: FrameKind[] = ["gilt", "walnut", "black", "gilt", "black", "walnut"];

const FRAME_STYLE: Record<FrameKind, React.CSSProperties> = {
  gilt: {
    padding: 9,
    background: "linear-gradient(135deg,#7a5a2a 0%,#d9bb7c 28%,#8a6a36 52%,#caa565 78%,#6b4e22 100%)",
  },
  walnut: {
    padding: 11,
    background: "linear-gradient(160deg,#4b3424 0%,#2c1d13 60%,#3b291b 100%)",
  },
  black: {
    padding: 8,
    background: "#0b0b0a",
    outline: "1px solid rgba(239,233,222,0.06)",
  },
};

function Frame({ p, kind, eager }: { p: Painting; kind: FrameKind; eager: boolean }) {
  const portrait = p.h >= p.w;
  // Portraits share one height; landscapes sit a little lower so the eye line holds
  const h = portrait ? "var(--frame-h)" : "calc(var(--frame-h) * 0.74)";
  return (
    <figure className="relative shrink-0 flex flex-col items-start" style={{ marginTop: portrait ? 0 : "calc(var(--frame-h) * 0.08)" }}>
      {/* Picture light: brass bar and the pool of light it throws on the wall */}
      <span aria-hidden className="absolute left-1/2 -translate-x-1/2 pointer-events-none"
        style={{ top: -34, width: "170%", height: "calc(var(--frame-h) * 1.25)",
          background: "radial-gradient(50% 60% at 50% 0%, rgba(255,228,180,0.13), rgba(255,228,180,0) 70%)" }} />
      <span aria-hidden className="absolute left-1/2 -translate-x-1/2"
        style={{ top: -22, width: "34%", height: 5, borderRadius: 3,
          background: "linear-gradient(#6f5a3a,#2d241a)", boxShadow: "0 2px 3px rgba(0,0,0,0.5)" }} />

      <div style={{ ...FRAME_STYLE[kind], borderRadius: 1,
        boxShadow: "0 28px 36px -18px rgba(0,0,0,0.85), 0 2px 0 rgba(255,255,255,0.03) inset" }}>
        <img
          src={p.src}
          alt={`${p.title}, ${p.artist}`}
          width={p.w}
          height={p.h}
          loading={eager ? "eager" : "lazy"}
          decoding="async"
          draggable={false}
          className="block"
          style={{ height: h, width: "auto", boxShadow: "0 0 0 1px rgba(0,0,0,0.6), inset 0 0 12px rgba(0,0,0,0.4)" }}
        />
      </div>

      {/* Wall label */}
      <figcaption className="mt-4 max-w-[220px]" style={{ color: "rgba(239,233,222,0.72)" }}>
        <span className="t-label block" style={{ color: "rgba(239,233,222,0.86)" }}>{p.artist}</span>
        <span className="block text-[12px] leading-snug mt-1">{p.title}, {p.date}</span>
      </figcaption>
    </figure>
  );
}

export default function GalleryWall({ paintings }: { paintings: Painting[] }) {
  // Two copies so the loop is seamless: the track slides from -50% to 0
  const loop = [...paintings, ...paintings];
  return (
    <div
      className="wall relative w-full overflow-hidden"
      tabIndex={0}
      aria-label="A wall of public-domain paintings. Hover or focus to pause."
      style={{ ["--frame-h" as string]: "clamp(150px, 27vh, 300px)", paddingTop: 44, paddingBottom: 8 }}
    >
      <div className="wall-track flex items-start gap-[clamp(48px,6vw,96px)] w-max pr-[clamp(48px,6vw,96px)]">
        {loop.map((p, i) => (
          <Frame key={`${p.id}-${i}`} p={p} kind={FRAME_ORDER[i % FRAME_ORDER.length]} eager={i < 8} />
        ))}
      </div>
      {/* Soft edges so frames enter and leave the room rather than the screen */}
      <div aria-hidden className="absolute inset-y-0 left-0 w-[12vw] pointer-events-none" style={{ background: "linear-gradient(90deg,#0E0D0C,rgba(14,13,12,0))" }} />
      <div aria-hidden className="absolute inset-y-0 right-0 w-[12vw] pointer-events-none" style={{ background: "linear-gradient(270deg,#0E0D0C,rgba(14,13,12,0))" }} />
    </div>
  );
}
