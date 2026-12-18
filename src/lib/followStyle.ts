import type { CSSProperties } from "react";

/**
 * Style for Follow buttons everywhere. Neutral on purpose: gilt (--accent)
 * is kept for buying and hiring, and the art carries the colour.
 *  - Not following: solid primary (ink on light themes, off-white on dark)
 *  - Following: quiet outline, so it reads as a different state
 */
export function followStyle(following: boolean): CSSProperties {
  return following
    ? { background: "transparent", color: "var(--text-2)", border: "1px solid var(--border-card)" }
    : { background: "var(--buy-bg)", color: "var(--buy-text)", border: "1px solid var(--buy-bg)" };
}
