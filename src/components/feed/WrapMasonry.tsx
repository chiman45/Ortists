"use client";

import { useCallback, useLayoutEffect, useRef, useState, type ReactNode } from "react";
import { type Post as DbPost } from "@/lib/db/posts";
import FeedCard from "./FeedCard";
import { toGridPost } from "./MasonryGrid";

/**
 * A masonry wall that wraps around a lead block (the artwork and its label).
 * Columns beside the lead start at the top; columns under it start where it
 * ends, so related work fills the right side and then the space below as one
 * wall. CSS columns can't flow around a block, so cards are measured and
 * placed by hand (shortest column first).
 */

const GAP = 16;          // between columns
const LABEL_W = 380;     // the label column beside the image, plus its gap
const LABEL_GAP = 40;
const LEAD_AIR = 24;     // extra space between the label and the wall
const BELOW_AIR = 64;    // space between the lead and the cards under it

type Layout = {
  colW: number;
  leadW: number | null;          // null = full width (narrow screens)
  head: { x: number; y: number; w: number };
  items: { x: number; y: number }[];
  h: number;
};

export default function WrapMasonry({ posts, heading, children }: { posts: DbPost[]; heading: ReactNode; children: ReactNode }) {
  const wrapRef = useRef<HTMLDivElement>(null);
  const leadRef = useRef<HTMLDivElement>(null);
  const headRef = useRef<HTMLDivElement>(null);
  const itemRefs = useRef<(HTMLDivElement | null)[]>([]);
  const [lay, setLay] = useState<Layout | null>(null);

  const layout = useCallback(() => {
    const wrap = wrapRef.current, lead = leadRef.current;
    if (!wrap || !lead) return;
    const W = wrap.clientWidth;
    const wide = window.matchMedia("(min-width: 1024px)").matches;
    const target = wide ? 300 : 220;
    const cols = Math.max(1, Math.round((W + GAP) / (target + GAP)));
    const colW = (W - GAP * (cols - 1)) / cols;
    const pitch = colW + GAP;

    // The lead takes as many columns as the image (at its own size) plus the
    // label need; the rest sit beside it. Keep at least 2 beside when there's room.
    let k = cols;
    if (wide && cols >= 3) {
      const artW = lead.querySelector<HTMLElement>("[data-lead-art]")?.offsetWidth ?? 400;
      const need = artW + LABEL_GAP + LABEL_W + LEAD_AIR;
      k = Math.min(cols >= 6 ? cols - 2 : cols - 1, Math.max(2, Math.ceil((need + GAP) / pitch)));
    }
    const beside = k < cols;

    const leadH = lead.offsetHeight;
    const headH = headRef.current?.offsetHeight ?? 0;
    let head: Layout["head"];
    const tops: number[] = [];
    if (beside) {
      head = { x: k * pitch, y: 0, w: W - k * pitch };
      for (let c = 0; c < cols; c++) tops.push(c < k ? leadH + BELOW_AIR : headH + GAP);
    } else {
      head = { x: 0, y: leadH + BELOW_AIR, w: W };
      for (let c = 0; c < cols; c++) tops.push(leadH + BELOW_AIR + headH + GAP);
    }

    const items = posts.map((_, i) => {
      let c = 0;
      for (let j = 1; j < cols; j++) if (tops[j] < tops[c] - 1) c = j;
      const pos = { x: c * pitch, y: tops[c] };
      tops[c] += itemRefs.current[i]?.offsetHeight ?? 0;
      return pos;
    });

    const next: Layout = {
      colW, leadW: beside ? k * pitch - GAP - LEAD_AIR : null, head, items,
      h: Math.max(leadH, ...tops),
    };
    setLay(prev => (prev && JSON.stringify(prev) === JSON.stringify(next) ? prev : next));
  }, [posts]);

  useLayoutEffect(() => {
    layout();
    const ro = new ResizeObserver(() => layout());
    if (wrapRef.current) ro.observe(wrapRef.current);
    if (leadRef.current) ro.observe(leadRef.current);
    if (headRef.current) ro.observe(headRef.current);
    itemRefs.current.forEach(el => el && ro.observe(el));
    return () => ro.disconnect();
  }, [layout]);

  const hasPosts = posts.length > 0;

  return (
    <div ref={wrapRef} className="relative" style={{ height: lay && hasPosts ? lay.h : undefined }}>
      <div ref={leadRef} style={{ width: lay?.leadW ?? undefined }}>
        {children}
      </div>

      {hasPosts && (
        <>
          <div ref={headRef} className="absolute" style={{ left: lay?.head.x ?? 0, top: lay?.head.y ?? 0, width: lay?.head.w ?? "100%", visibility: lay ? "visible" : "hidden" }}>
            {heading}
          </div>
          {posts.map((p, i) => (
            <div key={p.id} ref={el => { itemRefs.current[i] = el; }}
              className="absolute top-0 left-0 flow-root"
              style={{
                width: lay?.colW ?? 0,
                transform: lay ? `translate(${lay.items[i]?.x ?? 0}px, ${lay.items[i]?.y ?? 0}px)` : undefined,
                visibility: lay ? "visible" : "hidden",
              }}>
              <FeedCard post={toGridPost(p)} dbPost={p} priority={i < 6} />
            </div>
          ))}
        </>
      )}
    </div>
  );
}
