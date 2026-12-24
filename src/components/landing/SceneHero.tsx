"use client";
/* eslint-disable @next/next/no-img-element */

import Link from "next/link";
import { useState } from "react";
import type { Painting } from "@/lib/landingArt";

/**
 * Landing hero built on our own scene (public/art/hero-scene.jpg): a gilt
 * frame on a lit wall, visitors blurred in front. A public-domain painting is
 * hung inside the empty frame. The scene is scaled like object-fit: cover by
 * hand, so the painting stays locked to the frame at every screen size.
 *
 * The collection waits as small thumbnails, five each side of the frame.
 * Hovering one (or tapping, or tabbing to it) hangs it: it fades in over the
 * last one in under half a second, and stays until another is picked.
 */

const INK = "#F2ECE2";
const SOFT = "rgba(242,236,226,0.72)";

// The scene image and the frame opening inside it, in its own pixels
const SCENE = { src: "/art/hero-scene.jpg", w: 1672, h: 941 };
const OPENING = { x: 707, y: 259, w: 263, h: 283 };
const pct = (v: number, of: number) => `${(v / of) * 100}%`;
const pad = (n: number) => String(n).padStart(2, "0");
const EDGE = "clamp(16px,2.4vw,32px)";

function Thumbs({ items, active, onPick, className, style }: {
  items: { p: Painting; i: number }[];
  active: number;
  onPick: (i: number) => void;
  className?: string;
  style?: React.CSSProperties;
}) {
  return (
    <ul className={`flex gap-1.5 ${className ?? ""}`} style={style}>
      {items.map(({ p, i }, k) => {
        const on = i === active;
        return (
          <li key={p.key} className="thumb-in" style={{ animationDelay: `${300 + k * 60}ms` }}>
            <button type="button" aria-label={`Hang ${p.title} by ${p.artist}`} aria-pressed={on}
              onMouseEnter={() => onPick(i)} onFocus={() => onPick(i)} onClick={() => onPick(i)}
              className="thumb block overflow-hidden"
              style={{
                width: "var(--thumb)", height: "var(--thumb)", borderRadius: "var(--radius-art)",
                outline: on ? `1px solid ${INK}` : "1px solid transparent", outlineOffset: 2,
                transition: "outline-color 0.25s ease",
              }}>
              <img src={p.src} alt="" width={p.w} height={p.h} decoding="async" draggable={false}
                className="w-full h-full object-cover"
                style={{
                  filter: on ? "none" : "grayscale(1) contrast(1.05) brightness(0.8)",
                  transition: "filter 0.3s ease, transform 0.3s ease",
                }} />
            </button>
          </li>
        );
      })}
    </ul>
  );
}

export default function SceneHero({ paintings }: { paintings: Painting[] }) {
  const N = paintings.length;
  const [cur, setCur] = useState(0);
  const [prev, setPrev] = useState(-1);
  const [touched, setTouched] = useState(false);

  const hang = (i: number) => {
    setTouched(true);
    if (i === cur) return;
    setPrev(cur);
    setCur(i);
  };

  const all = paintings.map((p, i) => ({ p, i }));
  const half = Math.ceil(N / 2);
  const label = paintings[cur];

  return (
    <section className="relative overflow-hidden" style={{ height: "max(100svh, 620px)", background: "#120E0B" }}>
      <style>{`
        .scene-box { width: max(100vw, calc(max(100svh, 620px) * ${SCENE.w / SCENE.h})); aspect-ratio: ${SCENE.w} / ${SCENE.h}; }
        .hero-intro { top: 34%; }
        .hero-label { right: ${EDGE}; top: 61%; text-align: right; }
        .hero-title { font-size: clamp(44px, 10.4vw, 230px); white-space: nowrap; }
        .hero-thumbs { --thumb: clamp(40px, 3.3vw, 56px); }
        .thumb:hover img, .thumb:focus-visible img { filter: none !important; transform: scale(1.06); }
        /* The thumbnails arrive one by one as the page opens */
        @keyframes thumb-in {
          from { opacity: 0; transform: translateY(12px); filter: blur(6px); }
          to   { opacity: 1; transform: none; filter: none; }
        }
        .thumb-in { animation: thumb-in 0.8s cubic-bezier(0.2, 0.7, 0.2, 1) both; }
        @media (prefers-reduced-motion: reduce) { .thumb-in { animation: none; } }
        @media (max-width: 767px) {
          .hero-intro { top: 11%; }
          .hero-label { left: 16px; right: 16px; top: auto; bottom: 20%; text-align: left; }
          .hero-thumbs { --thumb: min(30px, calc((100vw - 32px - 54px) / 10)); }
          .hero-title { font-size: 18vw; white-space: normal; line-height: 0.86 !important; }
        }
      `}</style>

      {/* The scene, with the painting hung inside its frame */}
      <div className="scene-box absolute left-1/2 top-1/2 -translate-x-1/2 -translate-y-1/2">
        <img src={SCENE.src} alt="" width={SCENE.w} height={SCENE.h} fetchPriority="high" decoding="async"
          className="absolute inset-0 w-full h-full" draggable={false} />
        <div className="absolute overflow-hidden"
          style={{ left: pct(OPENING.x, SCENE.w), top: pct(OPENING.y, SCENE.h), width: pct(OPENING.w, SCENE.w), height: pct(OPENING.h, SCENE.h), background: "#1a1410" }}>
          {/* The new painting fades in over the last one; the rest wait unseen */}
          {all.map(({ p, i }) => (
            <img key={p.key} src={p.src} alt={i === cur ? `${p.title}, ${p.artist}, ${p.date}` : ""} aria-hidden={i !== cur}
              width={p.w} height={p.h} loading={i === 0 ? "eager" : "lazy"} decoding="async" draggable={false}
              className="absolute inset-0 w-full h-full object-cover"
              style={{
                opacity: i === cur || i === prev ? 1 : 0,
                zIndex: i === cur ? 2 : i === prev ? 1 : 0,
                transition: i === cur ? "opacity 0.42s cubic-bezier(0.3, 0.6, 0.3, 1)" : "none",
                filter: "brightness(0.9) saturate(0.95)",
              }} />
          ))}
          {/* Spotlight from above and the frame's shadow on the canvas, to match the room */}
          <span aria-hidden className="absolute inset-0 pointer-events-none z-[3]"
            style={{ background: "radial-gradient(90% 60% at 50% 0%, rgba(255,215,160,0.14), rgba(0,0,0,0) 70%), linear-gradient(180deg, rgba(0,0,0,0) 45%, rgba(0,0,0,0.35))", boxShadow: "inset 0 0 14px 2px rgba(0,0,0,0.7)" }} />
        </div>
      </div>

      {/* Darken the bottom so the title reads over the crowd */}
      <div aria-hidden className="absolute inset-x-0 bottom-0 h-[38%] z-10 pointer-events-none"
        style={{ background: "linear-gradient(180deg, rgba(10,8,6,0) 0%, rgba(10,8,6,0.55) 100%)" }} />

      {/* Top bar */}
      <header className="absolute inset-x-0 top-0 z-40 flex items-center justify-between pt-4" style={{ paddingInline: EDGE }}>
        <nav className="flex items-center gap-[clamp(14px,1.6vw,24px)] text-[13px]" style={{ color: INK }}>
          <Link href="/feed" className="hover:opacity-70 transition-opacity">Feed</Link>
          <Link href="/gallery" className="hover:opacity-70 transition-opacity">Gallery</Link>
          <Link href="/hiring" className="hidden sm:inline hover:opacity-70 transition-opacity">Hire</Link>
          <Link href="/about" className="hidden sm:inline hover:opacity-70 transition-opacity">About</Link>
        </nav>
        <Link href="/" aria-label="Ortists home" className="absolute left-1/2 top-3 -translate-x-1/2 transition-opacity hover:opacity-80">
          <img src="/login-image/ortists-badge.png" alt="Ortists" width={44} height={44} className="block w-11 h-11" draggable={false} />
        </Link>
        <div className="flex items-center gap-3 text-[13px]" style={{ color: INK }}>
          <Link href="/login" className="hidden sm:inline hover:opacity-70 transition-opacity">Log in</Link>
          <Link href="/login?mode=signup" className="flex items-center gap-1 group">
            <span className="h-7 px-3 inline-flex items-center rounded-full transition-colors group-hover:bg-[rgba(242,236,226,0.1)]" style={{ border: `1px solid ${SOFT}` }}>Sign up</span>
            <span className="w-7 h-7 inline-flex items-center justify-center rounded-md transition-colors group-hover:bg-[rgba(242,236,226,0.1)]" style={{ border: `1px solid ${SOFT}` }} aria-hidden>
              <svg width="11" height="11" viewBox="0 0 12 12" fill="none" stroke="currentColor" strokeWidth="1.4"><path d="M3 3l6 6M9 4v5H4" /></svg>
            </span>
          </Link>
        </div>
      </header>

      {/* Left: what this place is */}
      <p className="hero-intro absolute z-30 text-[12px] leading-[1.35] max-w-[30ch]"
        style={{ left: EDGE, color: INK, textShadow: "0 1px 12px rgba(0,0,0,0.6)" }}>
        A gallery for living artists. Show your work, sell your originals and get hired by people who want art made by hand.
      </p>

      {/* The collection, five each side of the frame (desktop) */}
      <div className="hero-thumbs hidden md:block">
        <Thumbs items={all.slice(0, half)} active={cur} onPick={hang}
          className="absolute z-30" style={{ left: EDGE, top: "51%" }} />
        <Thumbs items={all.slice(half)} active={cur} onPick={hang}
          className="absolute z-30" style={{ right: EDGE, top: "49%" }} />
      </div>

      {/* The wall label for what's hanging now (with the whole row of thumbnails on phones) */}
      <div className="hero-label hero-thumbs absolute z-30 text-[11px] leading-[1.4]" aria-live="polite"
        style={{ color: SOFT, textShadow: "0 1px 12px rgba(0,0,0,0.6)" }}>
        <Thumbs items={all} active={cur} onPick={hang} className="md:hidden mb-3" />
        <p className="tabular-nums" style={{ color: INK }}>{pad(cur + 1)} / {pad(N)}</p>
        <p className="mt-1 italic" style={{ color: INK, fontFamily: "var(--font-serif), Georgia, serif", fontSize: 13 }}>{label.title}</p>
        <p>{label.artist}, {label.date}</p>
        {!touched && (
          <p className="mt-2">
            <span className="hidden md:inline">Hover a painting to hang it</span>
            <span className="md:hidden">Tap a painting to hang it</span>
          </p>
        )}
      </div>

      {/* Title along the bottom edge, over the crowd */}
      <h1 className="hero-title absolute inset-x-0 bottom-0 z-30 text-center select-none pointer-events-none"
        style={{
          fontFamily: "var(--font-serif), Georgia, serif", fontWeight: 300, fontVariationSettings: "'opsz' 72",
          lineHeight: 0.8, letterSpacing: "-0.035em", color: INK, transform: "translateY(0.06em)",
        }}>
        Made by Living Hands
      </h1>
    </section>
  );
}
