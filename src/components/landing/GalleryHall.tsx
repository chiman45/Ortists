"use client";
/* eslint-disable @next/next/no-img-element */

import Link from "next/link";
import { useEffect, useState } from "react";
import type { Painting } from "@/lib/landingArt";

/**
 * The landing hero: standing in a dark gallery hall, looking at a wall of
 * three paintings. The side walls are two flat panels turned in CSS
 * perspective, so the room costs no 3D engine. Every few seconds the wall
 * changes to the next three paintings; the gilt bar shows the time left.
 */

const INK = "#F4EFE6";
const GILT = "#C8A15F";
const HOLD_MS = 7000;

function Frame({ set, slot, idx, size }: { set: [Painting, Painting, Painting][]; slot: 0 | 1 | 2; idx: number; size: "main" | "side" }) {
  return (
    <figure className="relative flex flex-col items-center">
      {/* Picture light and the pool it throws on the wall */}
      <span aria-hidden className="absolute left-1/2 -translate-x-1/2 pointer-events-none"
        style={{ top: "-30%", width: "190%", height: "170%",
          background: "radial-gradient(50% 32% at 50% 33%, rgba(255,222,170,0.20), rgba(255,222,170,0.05) 60%, rgba(255,222,170,0) 100%)" }} />
      <span aria-hidden className="absolute left-1/2 -translate-x-1/2 z-10"
        style={{ top: -26, width: "38%", height: 6, borderRadius: 3,
          background: "linear-gradient(#80694a,#2e2519)", boxShadow: "0 3px 4px rgba(0,0,0,0.6)" }} />

      {/* Gilt frame: outer moulding, dark inner lip, then the canvas */}
      <div className="relative"
        style={{
          padding: "clamp(10px, 1.1vw, 18px)",
          background: "linear-gradient(135deg,#6e5024 0%,#d6b778 22%,#8c6a34 45%,#e0c488 62%,#7a5a28 82%,#b8924f 100%)",
          boxShadow: "0 40px 60px -30px rgba(0,0,0,0.95), 0 0 0 1px rgba(0,0,0,0.5), inset 0 0 0 2px rgba(255,236,190,0.25)",
        }}>
        <div className="relative overflow-hidden"
          style={{
            height: size === "main" ? "var(--hall-h)" : "calc(var(--hall-h) * 0.9)",
            aspectRatio: "3 / 4",
            boxShadow: "0 0 0 3px #2a1e10, inset 0 0 0 1px rgba(0,0,0,0.6)",
            background: "#100e0c",
          }}>
          {set.map((s, i) => (
            <img key={s[slot].key} src={s[slot].src} alt={i === idx ? `${s[slot].title}, ${s[slot].artist}` : ""}
              aria-hidden={i !== idx}
              width={s[slot].w} height={s[slot].h}
              loading={i === 0 ? "eager" : "lazy"} decoding="async" draggable={false}
              fetchPriority={i === 0 && slot === 1 ? "high" : "auto"}
              className="absolute inset-0 w-full h-full object-cover"
              style={{ opacity: i === idx ? 1 : 0, transition: "opacity 1.6s ease" }} />
          ))}
          {/* Light falls from above: brighter at the top, falling off below */}
          <span aria-hidden className="absolute inset-0 pointer-events-none"
            style={{ background: "linear-gradient(180deg, rgba(255,230,190,0.08) 0%, rgba(0,0,0,0) 35%, rgba(0,0,0,0.35) 100%)" }} />
        </div>
      </div>

      {/* Wall label */}
      <figcaption className="mt-4 text-center max-w-[320px] min-h-[34px]" style={{ color: "rgba(244,239,230,0.6)" }}>
        <span className="text-[12px] leading-snug block transition-opacity duration-700" key={`${slot}-${idx}`}>
          {set[idx][slot].artist}, <span style={{ color: "rgba(244,239,230,0.45)" }}>{set[idx][slot].title}, {set[idx][slot].date}</span>
        </span>
      </figcaption>
    </figure>
  );
}

function SideWall({ side, painting }: { side: "left" | "right"; painting: Painting }) {
  const left = side === "left";
  // A flat trapezoid for the wall, darker towards the viewer. The one painting
  // on it is turned away in perspective, its far edge toward the back wall.
  return (
    <div aria-hidden className="hidden lg:flex absolute inset-y-0 items-center justify-center pointer-events-none"
      style={{
        [left ? "left" : "right"]: 0,
        width: "var(--side-w)",
        clipPath: left ? "polygon(0 0, 100% 13%, 100% 85%, 0 100%)" : "polygon(0 13%, 100% 0, 100% 100%, 0 85%)",
        background: left
          ? "linear-gradient(90deg, #030303 0%, #0e0c0a 45%, #1a1714 100%)"
          : "linear-gradient(270deg, #030303 0%, #0e0c0a 45%, #1a1714 100%)",
      }}>
      <div style={{
        transform: `perspective(700px) rotateY(${left ? 58 : -58}deg)`,
        transformOrigin: left ? "100% 50%" : "0% 50%",
        [left ? "marginLeft" : "marginRight"]: "18%",
        padding: 12,
        background: "linear-gradient(135deg,#5a4120,#b8975c 40%,#6b4f25 70%,#a07e45)",
        boxShadow: "0 30px 40px -20px rgba(0,0,0,0.9)",
        filter: "brightness(0.6)",
      }}>
        <img src={painting.src} alt="" width={painting.w} height={painting.h} loading="lazy" decoding="async"
          style={{ height: "calc(var(--hall-h) * 0.62)", width: "auto", display: "block" }} />
      </div>
    </div>
  );
}

export default function GalleryHall({ sets, sides }: { sets: [Painting, Painting, Painting][]; sides: { left: Painting; right: Painting } }) {
  const [idx, setIdx] = useState(0);
  const [still, setStill] = useState(false);

  useEffect(() => {
    const mq = window.matchMedia("(prefers-reduced-motion: reduce)");
    const sync = () => setStill(mq.matches);
    sync();
    mq.addEventListener("change", sync);
    return () => mq.removeEventListener("change", sync);
  }, []);

  // One timer per wall, restarted whenever the wall changes (also by a click)
  useEffect(() => {
    if (still) return;
    const t = setTimeout(() => setIdx(i => (i + 1) % sets.length), HOLD_MS);
    return () => clearTimeout(t);
  }, [idx, still, sets.length]);

  return (
    <section
      className="relative overflow-hidden flex flex-col"
      style={{
        minHeight: "max(100svh, 640px)",
        background: "#0B0A09",
        ["--hall-h" as string]: "clamp(220px, 42vh, 520px)",
        ["--side-w" as string]: "clamp(120px, 13vw, 240px)",
      }}
    >
      <style>{`@keyframes hall-fill { from { transform: scaleX(0); } to { transform: scaleX(1); } }`}</style>

      {/* Back wall: lit in the middle, falling into dark at the edges */}
      <div aria-hidden className="absolute inset-0"
        style={{ background: "radial-gradient(70% 60% at 50% 42%, #2b2824 0%, #1a1815 45%, #0B0A09 85%)" }} />
      {/* Floor */}
      <div aria-hidden className="absolute inset-x-0 bottom-0" style={{ height: "17%",
        background: "linear-gradient(180deg, #0f0d0b 0%, #070606 100%)", borderTop: "1px solid rgba(244,239,230,0.05)" }} />

      <SideWall side="left" painting={sides.left} />
      <SideWall side="right" painting={sides.right} />

      {/* The wall of three */}
      <div className="relative z-10 flex-1 flex items-center justify-center pt-[clamp(190px,28vh,290px)] pb-[clamp(24px,4vh,48px)]">
        <div className="flex items-start justify-center gap-[clamp(28px,4vw,72px)]">
          <div className="hidden md:block"><Frame set={sets} slot={0} idx={idx} size="side" /></div>
          <Frame set={sets} slot={1} idx={idx} size="main" />
          <div className="hidden md:block"><Frame set={sets} slot={2} idx={idx} size="side" /></div>
        </div>
      </div>

      {/* Vignette over everything but the words */}
      <div aria-hidden className="absolute inset-0 z-20 pointer-events-none"
        style={{ background: "radial-gradient(120% 95% at 50% 45%, rgba(0,0,0,0) 45%, rgba(0,0,0,0.55) 75%, rgba(0,0,0,0.92) 100%)" }} />

      {/* Title on the wall above the paintings, just touching their frames */}
      <div className="absolute inset-x-0 z-30 flex flex-col items-center text-center px-6 pointer-events-none"
        style={{ top: "clamp(84px, 11vh, 120px)" }}>
        <h1 className="uppercase" style={{ color: INK, fontSize: "clamp(36px, 5.4vw, 92px)", lineHeight: 0.9, letterSpacing: "-0.035em", fontWeight: 500, fontStretch: "92%", textShadow: "0 4px 40px rgba(0,0,0,0.7)" }}>
          A gallery for<br />living artists
        </h1>
        <p className="mt-3 text-[clamp(15px,1.4vw,20px)]" style={{ color: "rgba(244,239,230,0.85)", textShadow: "0 2px 20px rgba(0,0,0,0.8)" }}>
          [ ortists ]
        </p>
      </div>

      {/* Bottom: the gilt bar fills while this wall is up, then the next three are hung */}
      <div className="relative z-30 flex flex-col items-center gap-4 pb-[clamp(20px,4vh,36px)]">
        <p className="text-[13px] text-center leading-snug" style={{ color: "rgba(244,239,230,0.8)" }}>
          Where artists show their work, sell it and get hired.
        </p>
        <div className="flex md:hidden gap-3">
          <Link href="/hiring" className="inline-flex items-center h-11 px-5 t-small font-medium rounded-[var(--radius-ui)]" style={{ background: GILT, color: "#161513" }}>Hire an artist</Link>
          <Link href="/gallery" className="inline-flex items-center h-11 px-5 t-small font-medium rounded-[var(--radius-ui)]" style={{ color: INK, border: "1px solid rgba(244,239,230,0.25)" }}>Buy original art</Link>
        </div>
        <div className="flex items-center gap-8">
        <Link href="/hiring" className="hidden md:inline t-label transition-opacity hover:opacity-70" style={{ color: INK }}>Hire an artist</Link>
        <div className="flex items-center gap-2" role="group" aria-label="Choose a wall">
          {sets.map((_, i) => (
            <button key={i} onClick={() => setIdx(i)} aria-label={`Wall ${i + 1}`} aria-current={i === idx}
              className="relative h-[3px] rounded-full overflow-hidden"
              style={{ width: i === idx ? 120 : 28, background: "rgba(244,239,230,0.18)", transition: "width .5s ease" }}>
              {i === idx && (
                <span key={idx} className="absolute inset-0 rounded-full origin-left"
                  style={{ background: GILT, animation: still ? undefined : `hall-fill ${HOLD_MS}ms linear forwards` }} />
              )}
            </button>
          ))}
        </div>
        <Link href="/gallery" className="hidden md:inline t-label transition-opacity hover:opacity-70" style={{ color: INK }}>Buy original art</Link>
        </div>
      </div>
    </section>
  );
}
