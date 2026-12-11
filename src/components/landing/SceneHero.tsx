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
 */

const INK = "#F2ECE2";
const SOFT = "rgba(242,236,226,0.72)";

// The scene image and the frame opening inside it, in its own pixels
const SCENE = { src: "/art/hero-scene.jpg", w: 1672, h: 941 };
const OPENING = { x: 707, y: 259, w: 263, h: 283 };
const pct = (v: number, of: number) => `${(v / of) * 100}%`;

function Thumb({ p, onPick, style, delay }: { p: Painting; onPick: () => void; style: React.CSSProperties; delay: number }) {
  return (
    <button onClick={onPick} aria-label={`Hang ${p.title} by ${p.artist}`}
      className="thumb-in hidden md:block absolute z-20 overflow-hidden group"
      style={{ borderRadius: "var(--radius-art)", animationDelay: `${delay}ms`, ...style }}>
      <img src={p.src} alt="" width={p.w} height={p.h} loading="lazy" decoding="async"
        className="w-full h-full object-cover transition duration-500 group-hover:scale-[1.03]"
        style={{ filter: "grayscale(1) contrast(1.05) brightness(0.85)" }} />
    </button>
  );
}

export default function SceneHero({ paintings }: { paintings: Painting[] }) {
  // paintings[0] hangs first; the rest wait as thumbnails
  const [order, setOrder] = useState(paintings);
  const pick = (i: number) => setOrder(o => [o[i], ...o.filter((_, k) => k !== i)]);

  return (
    <section className="relative overflow-hidden" style={{ height: "max(100svh, 620px)", background: "#120E0B" }}>
      <style>{`
        .scene-box { width: max(100vw, calc(max(100svh, 620px) * ${SCENE.w / SCENE.h})); aspect-ratio: ${SCENE.w} / ${SCENE.h}; }
        .hero-intro { top: 34%; }
        .hero-title { font-size: clamp(44px, 10.4vw, 230px); white-space: nowrap; }
        /* The waiting exhibits arrive one by one as the page opens */
        @keyframes thumb-in {
          from { opacity: 0; transform: translateY(14px) scale(0.96); filter: blur(6px); }
          to   { opacity: 1; transform: none; filter: none; }
        }
        .thumb-in { animation: thumb-in 0.9s cubic-bezier(0.2, 0.7, 0.2, 1) both; }
        @media (prefers-reduced-motion: reduce) { .thumb-in { animation: none; } }
        @media (max-width: 767px) {
          .hero-intro { top: 11%; }
          .hero-title { font-size: 18vw; white-space: normal; line-height: 0.86 !important; }
        }
      `}</style>

      {/* The scene, with the painting hung inside its frame */}
      <div className="scene-box absolute left-1/2 top-1/2 -translate-x-1/2 -translate-y-1/2">
        <img src={SCENE.src} alt="" width={SCENE.w} height={SCENE.h} fetchPriority="high" decoding="async"
          className="absolute inset-0 w-full h-full" draggable={false} />
        <div className="absolute overflow-hidden"
          style={{ left: pct(OPENING.x, SCENE.w), top: pct(OPENING.y, SCENE.h), width: pct(OPENING.w, SCENE.w), height: pct(OPENING.h, SCENE.h), background: "#1a1410" }}>
          {order.map((p, i) => (
            <img key={p.key} src={p.src} alt={i === 0 ? `${p.title}, ${p.artist}, ${p.date}` : ""} aria-hidden={i !== 0}
              width={p.w} height={p.h} loading={i === 0 ? "eager" : "lazy"} decoding="async" draggable={false}
              className="absolute inset-0 w-full h-full object-cover"
              style={{ opacity: i === 0 ? 1 : 0, transition: "opacity 0.9s ease", filter: "brightness(0.9) saturate(0.95)" }} />
          ))}
          {/* Spotlight from above and the frame's shadow on the canvas, to match the room */}
          <span aria-hidden className="absolute inset-0 pointer-events-none"
            style={{ background: "radial-gradient(90% 60% at 50% 0%, rgba(255,215,160,0.14), rgba(0,0,0,0) 70%), linear-gradient(180deg, rgba(0,0,0,0) 45%, rgba(0,0,0,0.35))", boxShadow: "inset 0 0 14px 2px rgba(0,0,0,0.7)" }} />
        </div>
      </div>

      {/* Darken the bottom so the title reads over the crowd */}
      <div aria-hidden className="absolute inset-x-0 bottom-0 h-[38%] z-10 pointer-events-none"
        style={{ background: "linear-gradient(180deg, rgba(10,8,6,0) 0%, rgba(10,8,6,0.55) 100%)" }} />

      {/* Top bar */}
      <header className="absolute inset-x-0 top-0 z-40 flex items-center justify-between px-[clamp(16px,2.4vw,32px)] pt-4">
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
        style={{ left: "clamp(16px,2.4vw,32px)", color: INK, textShadow: "0 1px 12px rgba(0,0,0,0.6)" }}>
        A gallery for living artists. Show your work, sell your originals and get hired by people who want art made by hand.
      </p>

      {/* Next exhibits: click one to hang it in the frame */}
      {order[1] && <Thumb p={order[1]} onPick={() => pick(1)} delay={350}
        style={{ left: "clamp(16px,2.4vw,32px)", top: "51%", width: "clamp(110px, 9vw, 150px)", height: "clamp(100px, 8.5vw, 140px)" }} />}
      {order[2] && <Thumb p={order[2]} onPick={() => pick(2)} delay={500}
        style={{ right: "clamp(90px, 9vw, 150px)", top: "27%", width: "clamp(70px, 6vw, 92px)", height: "clamp(60px, 5vw, 80px)" }} />}
      {order[3] && <Thumb p={order[3]} onPick={() => pick(3)} delay={650}
        style={{ right: "clamp(16px,2.4vw,32px)", top: "40%", width: "clamp(100px, 8vw, 130px)", height: "clamp(90px, 7vw, 115px)" }} />}
      <span className="hidden md:block absolute z-30 text-[11px]" style={{ right: "clamp(16px,2.4vw,32px)", top: "61%", color: SOFT }}>scroll</span>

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
