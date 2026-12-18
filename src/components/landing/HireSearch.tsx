"use client";

import Link from "next/link";
import { useRouter } from "next/navigation";
import { useEffect, useRef, useState } from "react";

const ALL_SUGGESTIONS = [
  "Portrait", "Watercolor", "Acrylic Painting", "Oil Painting",
  "Sculpture", "Tribal Art", "Digital Art", "Printmaking",
  "Illustration", "Photography", "Mixed Media", "Mural Art",
  "Wood Carving", "Resin Art", "Charcoal Art", "Ink Art",
  "Abstract Art", "Warli Art", "Madhubani Art", "Gond Art",
  "Tanjore Painting", "Kalamkari", "Logo & Branding", "Character Design",
  "Concept Art", "3D Modeling", "Motion Graphics", "Fluid Art",
];
const QUICK = ["Portrait", "Madhubani Art", "Oil Painting", "Mural Art", "Watercolor", "Digital Art"];

const INK = "#EFE9DE";

/** Search artists by style; every pick goes to the hiring board. */
export default function HireSearch() {
  const router = useRouter();
  const [q, setQ] = useState("");
  const [open, setOpen] = useState(false);
  const boxRef = useRef<HTMLDivElement>(null);

  const suggestions = q.trim()
    ? ALL_SUGGESTIONS.filter(s => s.toLowerCase().includes(q.toLowerCase())).slice(0, 6)
    : ALL_SUGGESTIONS.slice(0, 6);

  function go(s: string) {
    setQ(""); setOpen(false);
    router.push(`/hiring?search=${encodeURIComponent(s)}`);
  }

  useEffect(() => {
    const h = (e: MouseEvent) => { if (boxRef.current && !boxRef.current.contains(e.target as Node)) setOpen(false); };
    document.addEventListener("mousedown", h);
    return () => document.removeEventListener("mousedown", h);
  }, []);

  return (
    <div>
      <div ref={boxRef} className="relative">
        <div className="flex items-center gap-3 h-12 px-4"
          style={{ borderRadius: "var(--radius-ui)", background: "rgba(239,233,222,0.05)", border: `1px solid ${open ? "rgba(239,233,222,0.32)" : "rgba(239,233,222,0.12)"}`, transition: "border-color .2s" }}>
          <svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="rgba(239,233,222,0.54)" strokeWidth="1.75" strokeLinecap="round" aria-hidden>
            <circle cx="11" cy="11" r="8" /><path d="m21 21-4.35-4.35" />
          </svg>
          <label htmlFor="hire-search" className="sr-only">Search artists by style</label>
          <input
            id="hire-search"
            value={q}
            onChange={e => setQ(e.target.value)}
            onFocus={() => setOpen(true)}
            onKeyDown={e => {
              if (e.key === "Enter" && q.trim()) go(q.trim());
              if (e.key === "Escape") setOpen(false);
            }}
            placeholder="Search a style, like Madhubani or watercolor"
            autoComplete="off"
            className="flex-1 min-w-0 bg-transparent outline-none t-small"
            style={{ color: INK }}
          />
        </div>
        {open && suggestions.length > 0 && (
          <ul className="absolute left-0 right-0 top-full mt-2 p-1.5 z-30"
            style={{ borderRadius: "var(--radius-ui)", background: "#161513", border: "1px solid rgba(239,233,222,0.11)", boxShadow: "0 20px 50px rgba(0,0,0,0.6)" }}>
            {suggestions.map(s => (
              <li key={s}>
                <button onMouseDown={() => go(s)}
                  className="w-full text-left px-3 py-2.5 t-small rounded-md transition-colors duration-100 hover:bg-[rgba(239,233,222,0.07)]"
                  style={{ color: "rgba(239,233,222,0.8)" }}>
                  {s}
                </button>
              </li>
            ))}
          </ul>
        )}
      </div>
      <div className="flex flex-wrap gap-2 mt-4">
        {QUICK.map(c => (
          <Link key={c} href={`/hiring?search=${encodeURIComponent(c)}`}
            className="h-8 px-3 inline-flex items-center t-small rounded-md transition-colors duration-150 hover:bg-[rgba(239,233,222,0.06)]"
            style={{ border: "1px solid rgba(239,233,222,0.14)", color: "rgba(239,233,222,0.72)" }}>
            {c}
          </Link>
        ))}
      </div>
    </div>
  );
}
