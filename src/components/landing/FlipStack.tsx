"use client";
/* eslint-disable @next/next/no-img-element */

import Link from "next/link";
import { useCallback, useRef, useState } from "react";
import type { Painting } from "@/lib/landingArt";
import { useScrollProgress } from "./useScrollProgress";

/**
 * Big centred headline over a stack of paintings. Scrolling lifts the top
 * painting up and over, showing the next. When the last one is showing,
 * the section lets go and the page carries on.
 */
export default function FlipStack({ paintings }: { paintings: Painting[] }) {
  const n = paintings.length;
  const sectionRef = useRef<HTMLElement>(null);
  const cardRefs = useRef<(HTMLDivElement | null)[]>([]);
  const [current, setCurrent] = useState(0);
  const currentRef = useRef(0);

  const onProgress = useCallback((p: number) => {
    // The last 12% of the scroll holds on the final painting
    const x = Math.min(1, p / 0.88) * (n - 1);
    cardRefs.current.forEach((card, i) => {
      if (!card) return;
      const t = Math.min(1, Math.max(0, x - i));          // how far this card has lifted
      const depth = Math.max(0, i - x);                    // how far back in the stack
      const ease = t * t * (3 - 2 * t);
      card.style.transform =
        `translate3d(0, ${-ease * 64}vh, 0) rotateX(${ease * 62}deg) rotateZ(${-ease * 4}deg) ` +
        `translate3d(0, ${Math.min(depth, 4) * 12}px, 0) scale(${1 - Math.min(depth, 4) * 0.045})`;
      card.style.opacity = String(t > 0.85 ? 1 - (t - 0.85) / 0.15 : 1);
    });
    const idx = Math.min(n - 1, Math.round(x));
    if (idx !== currentRef.current) { currentRef.current = idx; setCurrent(idx); }
  }, [n]);

  useScrollProgress(sectionRef, onProgress, "pin");

  const p = paintings[current];
  const last = current === n - 1;

  return (
    <section ref={sectionRef} className="relative" style={{ height: `${n * 85 + 40}vh`, background: "#0A0908" }}>
      <div className="sticky top-0 h-[100svh] overflow-hidden flex flex-col">

        <p className="t-label text-center pt-[clamp(88px,13vh,140px)]" style={{ color: "rgba(239,233,222,0.62)" }}>
          (Five centuries of artists who started out unknown)
        </p>

        <div className="relative flex-1 flex items-center justify-center" style={{ perspective: "1400px" }}>
          {/* The stack */}
          <div className="relative" style={{ width: "clamp(220px, 30vw, 440px)", aspectRatio: "4 / 5" }}>
            {paintings.map((pt, i) => (
              <div
                key={pt.id}
                ref={el => { cardRefs.current[i] = el; }}
                className="absolute inset-0 overflow-hidden"
                style={{
                  zIndex: n - i,
                  transformOrigin: "50% 0%",
                  borderRadius: "var(--radius-art)",
                  boxShadow: "0 30px 60px -20px rgba(0,0,0,0.9)",
                  willChange: "transform",
                  transform: `translate3d(0, ${Math.min(i, 4) * 12}px, 0) scale(${1 - Math.min(i, 4) * 0.045})`,
                }}
              >
                <img src={pt.src} alt={`${pt.title}, ${pt.artist}`} width={pt.w} height={pt.h}
                  loading="lazy" decoding="async" draggable={false}
                  className="w-full h-full object-cover" />
              </div>
            ))}
          </div>

          {/* Headline sits over the paintings */}
          <h2 className="t-display absolute inset-x-0 text-center pointer-events-none px-[var(--gutter)]"
            style={{ zIndex: n + 1, color: "#F4EFE6", textShadow: "0 2px 40px rgba(0,0,0,0.45)" }}>
            Every master was <span className="t-serif">(once)</span> unknown
          </h2>
        </div>

        {/* Caption for the painting on top */}
        <div className="wrap flex items-end justify-between gap-6 pb-[clamp(24px,5vh,48px)]">
          <div className="min-w-0" aria-live="polite">
            <p className="t-label tabular-nums" style={{ color: "rgba(239,233,222,0.5)" }}>
              {String(current + 1).padStart(2, "0")} / {String(n).padStart(2, "0")}
            </p>
            <p className="t-small mt-1.5 truncate" style={{ color: "rgba(239,233,222,0.86)" }}>
              {p.artist}, <span style={{ color: "rgba(239,233,222,0.62)" }}>{p.title}, {p.date}</span>
            </p>
          </div>
          <Link
            href="/feed"
            className="shrink-0 t-small font-medium underline underline-offset-4 transition-opacity duration-300"
            style={{ color: "#C8A15F", textDecorationColor: "rgba(200,161,95,0.4)", opacity: last ? 1 : 0, pointerEvents: last ? "auto" : "none" }}
            tabIndex={last ? 0 : -1}
          >
            Meet the artists working now
          </Link>
        </div>
      </div>
    </section>
  );
}
