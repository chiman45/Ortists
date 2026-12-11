"use client";
/* eslint-disable @next/next/no-img-element */

import Link from "next/link";
import { useCallback, useRef } from "react";
import type { Painting } from "@/lib/landingArt";
import { useScrollProgress } from "./useScrollProgress";

/**
 * Boxes that start scattered and settle into the grid as you scroll in.
 * Scroll writes one CSS variable (--p) on the grid; each tile reads it.
 */

export type Tile = {
  key: string;
  index: string;           // "01 Discover"
  title: string;
  body: React.ReactNode;
  cta: { label: string; href: string; primary?: boolean };
  painting: Painting;
  paintingHeight?: string; // taller for the tile that spans two rows
  extra?: React.ReactNode;
  span: string;            // grid placement classes
  scatter: [number, number, number]; // dx px, dy px, rotate deg
  layout?: "stack" | "row";
};

const INK = "#EFE9DE";
const MUTED = "rgba(239,233,222,0.62)";
const GILT = "#C8A15F";

function Hung({ p, height }: { p: Painting; height: string }) {
  // The painting hangs on a wall panel, never cropped
  return (
    <figure className="flex flex-col items-center justify-center gap-3 py-8 px-6"
      style={{ background: "radial-gradient(80% 70% at 50% 30%, #23201c, #171513)" }}>
      <img src={p.src} alt={`${p.title}, ${p.artist}`} width={p.w} height={p.h}
        loading="lazy" decoding="async" draggable={false}
        style={{ height, width: "auto", maxWidth: "100%", objectFit: "contain",
          boxShadow: "0 0 0 6px #0b0b0a, 0 24px 30px -16px rgba(0,0,0,0.9)" }} />
      <figcaption className="text-[11px] text-center" style={{ color: "rgba(239,233,222,0.5)" }}>
        {p.artist}, {p.title}, {p.date}
      </figcaption>
    </figure>
  );
}

export default function AssembleGrid({ tiles }: { tiles: Tile[] }) {
  const gridRef = useRef<HTMLDivElement>(null);
  const onProgress = useCallback((p: number) => {
    const e = 1 - Math.pow(1 - p, 3);
    gridRef.current?.style.setProperty("--p", e.toFixed(4));
  }, []);
  useScrollProgress(gridRef, onProgress, "enter");

  return (
    <div ref={gridRef} className="assemble grid grid-cols-1 lg:grid-cols-12 gap-4" style={{ ["--p" as string]: 0 }}>
      {tiles.map(t => (
        <article
          key={t.key}
          className={`${t.span} flex ${t.layout === "row" ? "flex-col md:flex-row" : "flex-col"} overflow-hidden`}
          style={{
            ["--dx" as string]: t.scatter[0],
            ["--dy" as string]: t.scatter[1],
            ["--r" as string]: t.scatter[2],
            transform: "translate3d(calc(var(--dx) * (1 - var(--p)) * var(--spread) * 1px), calc(var(--dy) * (1 - var(--p)) * var(--spread) * 1px), 0) rotate(calc(var(--r) * (1 - var(--p)) * 1deg))",
            opacity: "calc(0.15 + var(--p) * 0.85)",
            background: "#121110",
            border: "1px solid rgba(239,233,222,0.08)",
            borderRadius: "var(--radius-art)",
            willChange: "transform",
          }}
        >
          <div className={t.layout === "row" ? "md:w-[42%] shrink-0" : ""}>
            <Hung p={t.painting} height={t.paintingHeight ?? (t.layout === "row" ? "clamp(200px, 26vw, 320px)" : "clamp(180px, 20vw, 260px)")} />
          </div>
          <div className="flex flex-col flex-1 p-[clamp(24px,3vw,40px)]">
            <p className="t-label" style={{ color: MUTED }}>{t.index}</p>
            <h3 className="t-h2 mt-4" style={{ color: INK }}>{t.title}</h3>
            <div className="t-body mt-4 max-w-[46ch]" style={{ color: MUTED }}>{t.body}</div>
            {t.extra && <div className="mt-7">{t.extra}</div>}
            <div className="mt-auto pt-8">
              {t.cta.primary ? (
                <Link href={t.cta.href}
                  className="inline-flex items-center h-11 px-5 t-small font-medium transition-opacity duration-150 hover:opacity-90"
                  style={{ borderRadius: "var(--radius-ui)", background: GILT, color: "#161513" }}>
                  {t.cta.label}
                </Link>
              ) : (
                <Link href={t.cta.href}
                  className="inline-flex items-center gap-2 t-small font-medium underline underline-offset-4 transition-opacity duration-150 hover:opacity-75"
                  style={{ color: INK, textDecorationColor: "rgba(239,233,222,0.3)" }}>
                  {t.cta.label}
                </Link>
              )}
            </div>
          </div>
        </article>
      ))}
    </div>
  );
}
