"use client";

import { useEffect, type RefObject } from "react";

/**
 * Calls `onProgress` with 0..1 as the user scrolls past `ref`, at most once
 * per frame. Native scrolling is never hijacked; this only reads position.
 *  - "pin":   0 when the section's top hits the viewport top, 1 when its
 *             bottom reaches the viewport bottom (for sticky sections).
 *  - "enter": 0 when the top enters at the bottom of the screen, 1 when the
 *             top has risen to 30% from the top.
 */
export function useScrollProgress(
  ref: RefObject<HTMLElement | null>,
  onProgress: (p: number) => void,
  mode: "pin" | "enter" = "pin",
) {
  useEffect(() => {
    const el = ref.current;
    if (!el) return;
    let frame = 0;
    const measure = () => {
      frame = 0;
      const r = el.getBoundingClientRect();
      const vh = window.innerHeight;
      const raw = mode === "pin"
        ? -r.top / Math.max(1, r.height - vh)
        : (vh - r.top) / (vh * 0.7);
      onProgress(Math.min(1, Math.max(0, raw)));
    };
    const onScroll = () => { if (!frame) frame = requestAnimationFrame(measure); };
    measure();
    window.addEventListener("scroll", onScroll, { passive: true });
    window.addEventListener("resize", onScroll);
    return () => {
      window.removeEventListener("scroll", onScroll);
      window.removeEventListener("resize", onScroll);
      if (frame) cancelAnimationFrame(frame);
    };
  // onProgress is expected to be stable (it writes to refs)
  // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [ref, mode]);
}
