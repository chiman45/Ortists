"use client";

import { useEffect, useRef } from "react";

/**
 * The landing page's cursor: a small dot exactly at the pointer and a larger
 * ring around it that follows a touch behind. Over anything clickable the
 * ring opens up; on press it tightens. Only for mouse and trackpad (touch
 * screens never see it). The page that uses it adds the `custom-cursor` class
 * to hide the system arrow.
 */
export default function LandingCursor() {
  const dot = useRef<HTMLDivElement>(null);
  const ring = useRef<HTMLDivElement>(null);

  useEffect(() => {
    if (!window.matchMedia("(pointer: fine)").matches) return;
    const reduce = window.matchMedia("(prefers-reduced-motion: reduce)").matches;
    const d = dot.current!, r = ring.current!;
    let x = -100, y = -100, rx = -100, ry = -100;
    let scale = 1, targetScale = 1, frame = 0, shown = false;

    const tick = () => {
      const k = reduce ? 1 : 0.2;
      rx += (x - rx) * k;
      ry += (y - ry) * k;
      scale += (targetScale - scale) * (reduce ? 1 : 0.22);
      d.style.transform = `translate3d(${x}px, ${y}px, 0) translate(-50%, -50%)`;
      r.style.transform = `translate3d(${rx}px, ${ry}px, 0) translate(-50%, -50%) scale(${scale})`;
      frame = requestAnimationFrame(tick);
    };

    const onMove = (e: PointerEvent) => {
      x = e.clientX; y = e.clientY;
      if (!shown) { rx = x; ry = y; shown = true; d.style.opacity = r.style.opacity = "1"; }
      const hit = (e.target as Element | null)?.closest?.("a, button, [role='button'], input, textarea, select, label");
      targetScale = hit ? 1.7 : 1;
      r.dataset.over = hit ? "1" : "";
    };
    const onDown = () => { targetScale *= 0.8; };
    const onUp = () => { targetScale /= 0.8; };
    const onLeave = () => { shown = false; d.style.opacity = r.style.opacity = "0"; };

    window.addEventListener("pointermove", onMove, { passive: true });
    window.addEventListener("pointerdown", onDown);
    window.addEventListener("pointerup", onUp);
    document.documentElement.addEventListener("pointerleave", onLeave);
    frame = requestAnimationFrame(tick);
    return () => {
      cancelAnimationFrame(frame);
      window.removeEventListener("pointermove", onMove);
      window.removeEventListener("pointerdown", onDown);
      window.removeEventListener("pointerup", onUp);
      document.documentElement.removeEventListener("pointerleave", onLeave);
    };
  }, []);

  return (
    <>
      <style>{`
        .lc { display: none; }
        @media (pointer: fine) {
          .lc { display: block; position: fixed; left: 0; top: 0; z-index: 9999; pointer-events: none;
                border-radius: 50%; opacity: 0; mix-blend-mode: difference; transition: opacity 0.2s ease; }
          .custom-cursor, .custom-cursor * { cursor: none !important; }
          .custom-cursor input, .custom-cursor textarea { cursor: text !important; }
        }
        .lc-dot { width: 6px; height: 6px; background: #fff; }
        .lc-ring { width: 34px; height: 34px; border: 1px solid rgba(255,255,255,0.85);
                   transition: opacity 0.2s ease, background-color 0.25s ease; }
        .lc-ring[data-over="1"] { background-color: rgba(255,255,255,0.08); }
      `}</style>
      <div ref={ring} aria-hidden className="lc lc-ring" />
      <div ref={dot} aria-hidden className="lc lc-dot" />
    </>
  );
}
