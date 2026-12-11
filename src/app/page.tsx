"use client";

import Link from "next/link";
import { useRouter } from "next/navigation";
import { useUser } from "@clerk/nextjs";
import { useEffect, useRef, useState } from "react";
import PublicNav from "@/components/layout/PublicNav";

const ACCENT = "#EFE9DE";
const BG     = "#121110";
const SURF   = "#181715";
const MUTED  = "#8A847A";

const FEATURED_ARTISTS = [
  { id: 1, name: "Aria Chen",      category: "Digital Art",   avatarSeed: "p-aria-1",   workImg: "/Landing-Images/33.jpeg" },
  { id: 2, name: "Marcus Webb",    category: "Photography",   avatarSeed: "p-marcus-2", workImg: "/Landing-Images/36.jpeg" },
  { id: 3, name: "Sofia Laurent",  category: "Oil Painting",  avatarSeed: "p-sofia-3",  workImg: "/Landing-Images/39.jpeg" },
  { id: 4, name: "Kenji Mori",     category: "Illustration",  avatarSeed: "p-kenji-4",  workImg: "/Landing-Images/42.jpeg" },
  { id: 5, name: "Amara Osei",     category: "Sculpture",     avatarSeed: "p-amara-5",  workImg: "/Landing-Images/45.jpeg" },
  { id: 6, name: "Lena Hoffmann",  category: "Mixed Media",   avatarSeed: "p-lena-6",   workImg: "/Landing-Images/47.jpeg" },
];

const STATS = [
  { value: "12,400+", label: "Artists"    },
  { value: "50,000+", label: "Projects"   },
  { value: "8,200+",  label: "Commissions"},
  { value: "2,100+",  label: "Listings"   },
];

const HERO_CATEGORIES = ["Portrait", "Watercolor", "Acrylic painting", "Oil painting", "Sculpture", "Tribal art", "Digital art", "Printmaking"];

/* ── Scroll-reveal ── */
function useReveal(threshold = 0.15) {
  const ref = useRef<HTMLDivElement>(null);
  const [revealed, setRevealed] = useState(false);
  useEffect(() => {
    const el = ref.current;
    if (!el) return;
    const obs = new IntersectionObserver(
      ([e]) => { if (e.isIntersecting) { setRevealed(true); obs.disconnect(); } },
      { threshold }
    );
    obs.observe(el);
    return () => obs.disconnect();
  }, [threshold]);
  return { ref, revealed };
}

function RevealFade({
  children, delay = 0, className = "", style = {},
}: { children: React.ReactNode; delay?: number; className?: string; style?: React.CSSProperties }) {
  const { ref, revealed } = useReveal(0.12);
  return (
    <div ref={ref} className={className} style={{
      ...style,
      opacity:    revealed ? 1 : 0,
      transform:  revealed ? "translateY(0)" : "translateY(16px)",
      transition: revealed
        ? `opacity 0.6s cubic-bezier(0.22,1,0.36,1) ${delay}s, transform 0.6s cubic-bezier(0.22,1,0.36,1) ${delay}s`
        : "none",
    }}>
      {children}
    </div>
  );
}

/* ── Thin divider line ── */
function Divider() {
  return <div style={{ height: 1, background: "rgba(239,233,222,0.08)" }} />;
}

const ALL_SUGGESTIONS = [
  "Portrait",        "Watercolor",       "Acrylic Painting",  "Oil Painting",
  "Sculpture",       "Tribal Art",       "Digital Art",       "Printmaking",
  "Illustration",    "Photography",      "Mixed Media",       "Mural Art",
  "Wood Carving",    "Resin Art",        "Charcoal Art",      "Ink Art",
  "Abstract Art",    "Warli Art",        "Madhubani Art",     "Gond Art",
  "Tanjore Painting","Kalamkari",        "Logo & Branding",   "Character Design",
  "Concept Art",     "3D Modeling",      "Motion Graphics",   "Fluid Art",
];

export default function LandingPage() {
  const router = useRouter();
  const { isLoaded, isSignedIn } = useUser();

  // Already logged in (session still valid) → straight to the app, no "Login" screen
  useEffect(() => {
    if (isLoaded && isSignedIn) router.replace("/feed");
  }, [isLoaded, isSignedIn, router]);
  const [heroSearch,   setHeroSearch]   = useState("");
  const [searchFocused, setSearchFocused] = useState(false);
  const searchRef = useRef<HTMLDivElement>(null);

  const suggestions = heroSearch.trim()
    ? ALL_SUGGESTIONS.filter(s => s.toLowerCase().includes(heroSearch.toLowerCase())).slice(0, 8)
    : ALL_SUGGESTIONS.slice(0, 8);

  const showDropdown = searchFocused && suggestions.length > 0;

  function pickSuggestion(s: string) {
    setHeroSearch("");
    setSearchFocused(false);
    router.push(`/hiring?search=${encodeURIComponent(s)}`);
  }

  // Close on outside click
  useEffect(() => {
    function handler(e: MouseEvent) {
      if (searchRef.current && !searchRef.current.contains(e.target as Node)) {
        setSearchFocused(false);
      }
    }
    document.addEventListener("mousedown", handler);
    return () => document.removeEventListener("mousedown", handler);
  }, []);

  return (
    <div style={{ background: BG, color: "#EFE9DE", overflowX: "hidden" }}>

      <PublicNav />

      {/* ════════════════════════════ HERO ════════════════════════════ */}
      <section className="relative w-full flex items-center justify-center" style={{ minHeight: "100svh" }}>

        {/* Static background */}
        <div className="absolute inset-0 overflow-hidden">
          {/* eslint-disable-next-line @next/next/no-img-element */}
          <img
            src="/Landing-Images/34.jpeg"
            alt=""
            className="absolute inset-0 w-full h-full object-cover"
            style={{ opacity: 0.18, filter: "saturate(0.9)" }}
          />
          {/* Bottom fade */}
          <div className="absolute bottom-0 inset-x-0 h-48" style={{
            background: `linear-gradient(to bottom, transparent, ${BG})`,
          }} />
        </div>

        {/* Centered content */}
        <div className="relative z-10 flex flex-col items-center text-center px-6 w-full" style={{ maxWidth: 860, paddingTop: "80px" }}>

          {/* Circular logo */}
          {/* eslint-disable-next-line @next/next/no-img-element */}
          <img
            src="/login-image/ortists-badge.png"
            alt="Ortists"
            style={{ width: "clamp(180px, 24vw, 280px)", height: "clamp(180px, 24vw, 280px)", objectFit: "contain", marginBottom: "2rem" }}
          />

          {/* Tagline */}
          <h1 className="mb-8 text-[22px] sm:text-[28px] font-medium leading-snug" style={{ color: "#EFE9DE", letterSpacing: "-0.01em" }}>
            Where artists show their work, sell it and get hired
          </h1>

          {/* One primary action, one secondary, and the gallery as a quiet link */}
          <div className="flex flex-wrap items-center justify-center gap-3 mb-4">
            <Link
              href="/hiring"
              className="flex items-center h-11 px-5 rounded-[10px] text-sm font-medium transition-[opacity,transform] duration-150 hover:opacity-90 active:scale-[0.98]"
              style={{ background: "#EFE9DE", color: "#161513" }}
            >
              Hire an artist
            </Link>
            <Link
              href="/login?mode=signup"
              className="flex items-center h-11 px-5 rounded-[10px] text-sm font-medium transition-colors duration-150 hover:bg-[rgba(239,233,222,0.06)]"
              style={{ color: "#EFE9DE", border: "1px solid rgba(239,233,222,0.2)" }}
            >
              Join as an artist
            </Link>
          </div>
          <Link
            href="/gallery"
            className="mb-10 text-sm underline underline-offset-4 decoration-[rgba(239,233,222,0.3)] transition-colors duration-150 hover:text-[#EFE9DE]"
            style={{ color: "rgba(239,233,222,0.62)" }}
          >
            Or buy original art in the gallery
          </Link>

          {/* Search bar + dropdown */}
          <div ref={searchRef} className="w-full max-w-[540px] mb-6 relative">
            <div
              className="flex items-center gap-3 h-12 px-4 rounded-[10px]"
              style={{
                background: "rgba(239,233,222,0.06)",
                border: `1px solid ${searchFocused ? "rgba(239,233,222,0.34)" : "rgba(239,233,222,0.11)"}`,
                backdropFilter: "blur(16px)",
                transition: "border-color 0.2s",
              }}
            >
              <svg xmlns="http://www.w3.org/2000/svg" width="15" height="15" viewBox="0 0 24 24" fill="none"
                stroke="rgba(239,233,222,0.54)" strokeWidth="1.75" strokeLinecap="round" strokeLinejoin="round">
                <circle cx="11" cy="11" r="8" /><path d="m21 21-4.35-4.35" />
              </svg>
              <input
                type="text"
                value={heroSearch}
                onChange={e => setHeroSearch(e.target.value)}
                onFocus={() => setSearchFocused(true)}
                onKeyDown={e => {
                  if (e.key === "Enter" && heroSearch.trim()) pickSuggestion(heroSearch.trim());
                  if (e.key === "Escape") setSearchFocused(false);
                }}
                placeholder="Search a style, like Madhubani or watercolor"
                className="flex-1 bg-transparent outline-none text-sm"
                style={{ color: "#EFE9DE" }}
              />
              {heroSearch && (
                <button onClick={() => setHeroSearch("")} aria-label="Clear search" style={{ color: "rgba(239,233,222,0.47)", lineHeight: 1 }}>
                  <svg xmlns="http://www.w3.org/2000/svg" width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.75" strokeLinecap="round"><path d="M18 6 6 18M6 6l12 12" /></svg>
                </button>
              )}
            </div>

            {/* Dropdown */}
            {showDropdown && (
              <div
                className="absolute left-0 right-0 top-full mt-2 rounded-xl overflow-hidden"
                style={{
                  background: "#161513",
                  border: "1px solid rgba(239,233,222,0.11)",
                  backdropFilter: "blur(24px)",
                  boxShadow: "0 20px 60px rgba(0,0,0,0.7)",
                  zIndex: 60,
                }}
              >
                <div className="px-3 pt-3 pb-1">
                  <p className="text-xs px-2 mb-2" style={{ color: "rgba(239,233,222,0.47)" }}>
                    {heroSearch.trim() ? "Matching categories" : "Popular searches"}
                  </p>
                  {suggestions.map(s => (
                    <button
                      key={s}
                      onMouseDown={() => pickSuggestion(s)}
                      className="w-full flex items-center gap-3 px-3 py-2.5 rounded-lg text-left text-[13px] transition duration-100 group"
                      style={{ color: "rgba(239,233,222,0.76)" }}
                      onMouseEnter={e => { (e.currentTarget as HTMLElement).style.background = "rgba(239,233,222,0.09)"; (e.currentTarget as HTMLElement).style.color = "#EFE9DE"; }}
                      onMouseLeave={e => { (e.currentTarget as HTMLElement).style.background = "transparent"; (e.currentTarget as HTMLElement).style.color = "rgba(239,233,222,0.76)"; }}
                    >
                      <svg xmlns="http://www.w3.org/2000/svg" width="12" height="12" viewBox="0 0 24 24" fill="none"
                        stroke="rgba(239,233,222,0.34)" strokeWidth="1.75" strokeLinecap="round" strokeLinejoin="round">
                        <circle cx="11" cy="11" r="8" /><path d="m21 21-4.35-4.35" />
                      </svg>
                      {s}
                      <span className="ml-auto text-[10px]" style={{ color: "rgba(239,233,222,0.34)" }}>→</span>
                    </button>
                  ))}
                </div>
                <div className="px-5 py-3 mt-1" style={{ borderTop: "1px solid rgba(239,233,222,0.08)" }}>
                  <button
                    onMouseDown={() => { if (heroSearch.trim()) pickSuggestion(heroSearch.trim()); else router.push("/hiring"); setSearchFocused(false); }}
                    className="text-xs font-medium transition-opacity hover:opacity-70"
                    style={{ color: ACCENT }}
                  >
                    Browse all artists →
                  </button>
                </div>
              </div>
            )}
          </div>

          {/* Category chips */}
          <div className="flex flex-wrap justify-center gap-2 mb-12 max-w-[640px]">
            {HERO_CATEGORIES.map(cat => (
              <Link
                key={cat}
                href={`/hiring?search=${encodeURIComponent(cat)}`}
                className="flex items-center h-8 px-3 rounded-lg text-[13px] transition-colors duration-150 hover:bg-[rgba(239,233,222,0.06)] hover:text-[#EFE9DE]"
                style={{ border: "1px solid rgba(239,233,222,0.14)", color: "rgba(239,233,222,0.7)" }}
              >
                {cat}
              </Link>
            ))}
          </div>

        </div>

        {/* Scroll indicator */}
        <button
          onClick={() => window.scrollTo({ top: window.innerHeight * 0.9, behavior: "smooth" })}
          aria-label="Scroll down"
          className="absolute left-1/2 -translate-x-1/2 flex flex-col items-center gap-2 transition-opacity duration-300 hover:opacity-70"
          style={{ color: "rgba(239,233,222,0.62)", bottom: "16px" }}
        >
          <span className="text-[11px]">Scroll</span>
          <svg xmlns="http://www.w3.org/2000/svg" width="16" height="16" viewBox="0 0 24 24" fill="none"
            stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round">
            <path d="m6 9 6 6 6-6" />
          </svg>
        </button>

      </section>

      {/* ════════════════════════════ S2 – CREATIVE FEED ════════════════════════════ */}
      <section className="relative py-28 md:py-44 px-8 md:px-14 lg:px-20">
        <div className="max-w-7xl mx-auto grid grid-cols-1 lg:grid-cols-2 items-center gap-16 lg:gap-32">

          {/* Image */}
          <RevealFade>
            <div className="relative overflow-hidden" style={{ borderRadius: 12, aspectRatio: "3/4" }}>
              {/* eslint-disable-next-line @next/next/no-img-element */}
              <img
                src="/Landing-Images/Message_2.jpg"
                alt="Creative Feed"
                className="w-full h-full object-cover transition-transform duration-1000"
              />
              <div className="absolute inset-0 pointer-events-none" style={{
                background: "linear-gradient(to top, rgba(5,5,5,0.55) 0%, transparent 55%)",
              }} />
              <span
                className="absolute top-4 left-4 text-[11px] font-medium px-2 py-1 rounded-md"
                style={{ background: "rgba(5,5,5,0.65)", color: MUTED, backdropFilter: "blur(8px)", border: "1px solid rgba(239,233,222,0.08)" }}
              >
                Featured work
              </span>
            </div>
          </RevealFade>

          {/* Text */}
          <RevealFade delay={0.18}>
            <p className="text-[11px] font-medium mb-6" style={{ color: MUTED }}>
              01 — Discover
            </p>
            <h2 className={`mb-7 leading-[1.08]`}
              style={{ fontSize: "clamp(36px, 4.2vw, 60px)", fontWeight: 500, letterSpacing: "-0.03em" }}>
              Creative feed
            </h2>
            <p className="text-[17px] leading-[1.8] mb-10" style={{ color: MUTED, maxWidth: 380 }}>
              Discover artwork, stories, and creative projects from artists around the world.
            </p>
            <Link
              href="/feed"
              className="inline-flex items-center gap-3 text-sm font-medium transition-opacity duration-150 hover:opacity-75"
              style={{ color: ACCENT }}
            >
              Enter the feed <span>→</span>
            </Link>
          </RevealFade>
        </div>
      </section>

      <Divider />

      {/* ════════════════════════════ S3 – HIRE ARTISTS ════════════════════════════ */}
      <section className="relative py-28 md:py-44 px-8 md:px-14 lg:px-20" style={{ background: SURF }}>
        <div className="max-w-7xl mx-auto grid grid-cols-1 lg:grid-cols-2 items-center gap-16 lg:gap-32">

          {/* Text */}
          <RevealFade>
            <p className="text-[11px] font-medium mb-6" style={{ color: MUTED }}>
              02 — Commission
            </p>
            <h2 className={`mb-7 leading-[1.08]`}
              style={{ fontSize: "clamp(36px, 4.2vw, 60px)", fontWeight: 500, letterSpacing: "-0.03em" }}>
              Hire artists
            </h2>
            <div className="mb-8 pb-8" style={{ borderBottom: "1px solid rgba(239,233,222,0.08)" }}>
              <p className="text-[15px] font-medium leading-[1.7] mb-2" style={{ color: "#EFE9DE" }}>
                A wall is not just a wall. It is a feeling waiting to be painted.
              </p>
              <p className="text-[13px] leading-[1.8] mb-3" style={{ color: MUTED }}>
                Bring life, warmth, and emotion into your home with original handmade artwork created by talented artists from across India and beyond.
              </p>
              <p className="text-[13px]" style={{ color: MUTED }}>
                Hire an artist and make your home feel like home
              </p>
            </div>

            <Link
              href="/hiring"
              className="inline-flex items-center gap-3 text-sm font-medium transition-opacity duration-150 hover:opacity-75"
              style={{ color: ACCENT }}
            >
              Explore artists <span>→</span>
            </Link>
          </RevealFade>

          {/* Image */}
          <RevealFade delay={0.18}>
            <div className="relative overflow-hidden" style={{ borderRadius: 12, aspectRatio: "3/4" }}>
              {/* eslint-disable-next-line @next/next/no-img-element */}
              <img
                src="/Landing-Images/Message_1.jpg"
                alt="Hire Artists"
                className="w-full h-full object-cover transition-transform duration-1000"
              />
              <div className="absolute inset-0 pointer-events-none" style={{
                background: "linear-gradient(to bottom, transparent 55%, rgba(5,5,5,0.45) 100%)",
              }} />
            </div>
          </RevealFade>
        </div>
      </section>

      <Divider />

      {/* ════════════════════════════ S4 – Gallery ════════════════════════════ */}
      <section className="relative py-28 md:py-44 px-8 md:px-14 lg:px-20">
        <div className="max-w-7xl mx-auto grid grid-cols-1 lg:grid-cols-2 items-center gap-16 lg:gap-32">

          {/* Image */}
          <RevealFade>
            <div className="relative overflow-hidden" style={{ borderRadius: 12, aspectRatio: "1/1" }}>
              {/* eslint-disable-next-line @next/next/no-img-element */}
              <img
                src="/Landing-Images/Gallery_Showcase.jpg"
                alt="Gallery"
                className="w-full h-full object-cover transition-transform duration-1000"
              />
              <div className="absolute inset-0 pointer-events-none" style={{
                background: "linear-gradient(to top, rgba(5,5,5,0.55) 0%, transparent 55%)",
              }} />
            </div>
          </RevealFade>

          {/* Text */}
          <RevealFade delay={0.18}>
            <p className="text-[11px] font-medium mb-6" style={{ color: MUTED }}>
              03 — Collect
            </p>
            <h2 className={`mb-7 leading-[1.08]`}
              style={{ fontSize: "clamp(36px, 4.2vw, 60px)", fontWeight: 500, letterSpacing: "-0.03em" }}>
              Gallery
            </h2>
            <p className="text-[17px] leading-[1.8] mb-10" style={{ color: MUTED, maxWidth: 380 }}>
              Discover creative products, commissions, and artwork available directly from creators.
            </p>
            <Link
              href="/gallery"
              className="inline-flex items-center gap-3 text-sm font-medium transition-opacity duration-150 hover:opacity-75"
              style={{ color: ACCENT }}
            >
              Visit the gallery <span>→</span>
            </Link>
          </RevealFade>
        </div>
      </section>

      <Divider />

      {/* ════════════════════════════ S5 – CREATE PROFILE ════════════════════════════ */}
      <section className="relative py-28 md:py-44 px-8 md:px-14 lg:px-20" style={{ background: SURF }}>
        <div className="max-w-7xl mx-auto grid grid-cols-1 lg:grid-cols-2 items-center gap-16 lg:gap-32">

          {/* Text */}
          <RevealFade>
            <p className="text-[11px] font-medium mb-6" style={{ color: MUTED }}>
              04 — Grow
            </p>
            <p className="text-[15px] leading-[1.7] mb-6" style={{ color: "#EFE9DE", maxWidth: 400 }}>
              Your art deserves to be seen, valued, and hired.<br />
              Create your Ortists profile and let the world discover your talent.
            </p>
            <h2 className={`mb-7 leading-[1.08]`}
              style={{ fontSize: "clamp(36px, 4.2vw, 60px)", fontWeight: 500, letterSpacing: "-0.03em" }}>
              Create your<br />profile
            </h2>
            <p className="text-[17px] leading-[1.8] mb-10" style={{ color: MUTED, maxWidth: 380 }}>
              Build a portfolio, share your journey, and grow your creative presence.
            </p>
            <Link
              href="/login"
              className="inline-flex items-center h-11 px-5 rounded-[10px] text-sm font-medium transition-[opacity,transform] duration-150 hover:opacity-90 active:scale-[0.98]"
              style={{ background: ACCENT, color: "#161513" }}
            >
              Get started
            </Link>
          </RevealFade>

          {/* Image */}
          <RevealFade delay={0.18}>
            <div className="relative overflow-hidden" style={{ borderRadius: 12, aspectRatio: "3/4" }}>
              {/* eslint-disable-next-line @next/next/no-img-element */}
              <img
                src="/Landing-Images/Message_4.jpg"
                alt="Create Profile"
                className="w-full h-full object-cover transition-transform duration-1000"
              />
            </div>
          </RevealFade>
        </div>
      </section>

      {/* ════════════════════════════ S6 – FEATURED ARTISTS ════════════════════════════ */}
      <section className="py-28 md:py-40 overflow-hidden">

        <RevealFade className="px-8 md:px-14 lg:px-20 mb-14">
          <div className="max-w-7xl mx-auto flex items-end justify-between">
            <div>
              <p className="text-[11px] font-medium mb-4" style={{ color: MUTED }}>
                05 — Artists
              </p>
              <h2 className={`leading-[1.08]`}
                style={{ fontSize: "clamp(34px, 4vw, 56px)", fontWeight: 500, letterSpacing: "-0.03em" }}>
                Featured artists
              </h2>
            </div>
            <Link
              href="/hiring"
              className="hidden md:flex items-center gap-2 text-sm font-medium transition-colors duration-200 hover:text-[#EFE9DE]"
              style={{ color: MUTED }}
            >
              View all <span>→</span>
            </Link>
          </div>
        </RevealFade>

        {/* Featured artists: a row you scroll yourself */}
        <div className="overflow-x-auto px-8 md:px-14 lg:px-20 pb-2" style={{ scrollbarWidth: "none" }}>
          <div className="flex gap-4 snap-x snap-mandatory" style={{ width: "max-content" }}>
            {FEATURED_ARTISTS.map((artist, i) => (
              <Link
                key={`${artist.id}-${i}`}
                href={`/hiring?search=${encodeURIComponent(artist.category)}`}
                className="group block shrink-0 snap-start"
                style={{ width: 276, background: SURF, borderRadius: 12, overflow: "hidden", border: "1px solid rgba(239,233,222,0.08)", textDecoration: "none" }}
              >
                {/* Work image */}
                <div className="relative overflow-hidden" style={{ height: 360 }}>
                  {/* eslint-disable-next-line @next/next/no-img-element */}
                  <img
                    src={artist.workImg}
                    alt={artist.name}
                    className="w-full h-full object-cover transition-transform duration-700"
                  />
                  <div className="absolute inset-0 pointer-events-none" style={{
                    background: "linear-gradient(to top, rgba(5,5,5,0.75) 0%, transparent 50%)",
                  }} />
                  <div
                    className="absolute inset-0 flex items-center justify-center opacity-0 group-hover:opacity-100 transition-opacity duration-300"
                    style={{ background: "rgba(0,0,0,0.35)" }}
                  >
                    <span
                      className="flex items-center h-9 px-4 rounded-[10px] text-xs font-medium"
                      style={{ background: ACCENT, color: "#161513" }}
                    >
                      Explore {artist.category} →
                    </span>
                  </div>
                </div>
                {/* Info */}
                <div className="p-5 flex items-center gap-3">
                  {/* eslint-disable-next-line @next/next/no-img-element */}
                  <img
                    src={`https://picsum.photos/seed/${artist.avatarSeed}/80/80`}
                    alt={artist.name}
                    className="w-10 h-10 rounded-full object-cover shrink-0"
                    style={{ background: "rgba(239,233,222,0.09)" }}
                  />
                  <div className="min-w-0">
                    <p className="text-[13px] font-medium" style={{ color: "#EFE9DE" }}>{artist.name}</p>
                    <p className="text-[11px]" style={{ color: MUTED }}>{artist.category}</p>
                  </div>
                </div>
              </Link>
            ))}
          </div>
        </div>
      </section>

      <Divider />

      {/* ════════════════════════════ S7 – STATS ════════════════════════════ */}
      <section
        className="relative py-28 md:py-44 px-8 md:px-14 lg:px-20 overflow-hidden"
        style={{ background: SURF }}
      >
        <div className="relative max-w-7xl mx-auto">
          <RevealFade className="text-center mb-20">
            <p className="text-[11px] font-medium mb-5" style={{ color: MUTED }}>
              By the numbers
            </p>
            <h2 className={`leading-[1.1]`}
              style={{ fontSize: "clamp(30px, 4vw, 48px)", fontWeight: 500, letterSpacing: "-0.02em", color: "#EFE9DE" }}>
              A growing creative community
            </h2>
          </RevealFade>

          <div className="grid grid-cols-2 md:grid-cols-4 gap-px" style={{ background: "rgba(239,233,222,0.04)" }}>
            {STATS.map((stat, i) => (
              <RevealFade
                key={stat.label}
                delay={i * 0.09}
                className="flex flex-col items-center justify-center py-16 px-6 text-center"
                style={{ background: SURF }}
              >
                <p
                  className="font-medium mb-2 tabular-nums"
                  style={{ fontSize: "clamp(36px, 4.5vw, 60px)", letterSpacing: "-0.02em", color: ACCENT }}
                >
                  {stat.value}
                </p>
                <p className="text-sm" style={{ color: MUTED }}>
                  {stat.label}
                </p>
              </RevealFade>
            ))}
          </div>
        </div>
      </section>

      {/* ════════════════════════════ FOOTER ════════════════════════════ */}
      <footer
        className="relative pt-28 md:pt-36 pb-10 px-8 md:px-14 lg:px-20 overflow-hidden"
        style={{ background: "#08080C", borderTop: "1px solid rgba(239,233,222,0.08)" }}
      >
        <div className="max-w-7xl mx-auto">

          {/* Static wordmark */}
          <div className="mb-16 pb-16" style={{ borderBottom: "1px solid rgba(239,233,222,0.08)" }}>
            <h2
              className={`font-semibold leading-none select-none`}
              style={{
                fontSize: "clamp(66px, 16vw, 232px)",
                color: "rgba(239,233,222,0.06)",
                letterSpacing: "-0.03em",
                whiteSpace: "nowrap",
              }}
            >
              Ortists<sup style={{ fontSize: "0.3em" }}>™</sup>
            </h2>
          </div>

          {/* Links grid */}
          <RevealFade delay={0.1}>
            <div className="grid grid-cols-2 md:grid-cols-5 gap-10 mb-20">
              {/* Brand */}
              <div className="col-span-2 md:col-span-1">
                <div className="flex items-center gap-2.5 mb-4">
                  {/* eslint-disable-next-line @next/next/no-img-element */}
                  <img src="/login-image/ortists-badge.png" alt="Ortists" className="w-7 h-7 rounded-md object-cover" />
                  <span className="font-semibold text-[#EFE9DE] text-[15px]">Ortists<sup style={{ fontSize: "0.5em", color: ACCENT }}>™</sup></span>
                </div>
                <p className="text-[13px] leading-relaxed mb-7" style={{ color: MUTED, maxWidth: 220 }}>
                  A creative ecosystem for artists to showcase, connect, and thrive.
                </p>
                {/* Socials */}
                <div className="flex gap-3">
                  {[
                    { label: "Facebook", path: "M18 2h-3a5 5 0 0 0-5 5v3H7v4h3v8h4v-8h3l1-4h-4V7a1 1 0 0 1 1-1h3z" },
                    { label: "Instagram", path: "M16 11.37A4 4 0 1 1 12.63 8 4 4 0 0 1 16 11.37zM17.5 6.5h.01M7.5 2h9a5.5 5.5 0 0 1 5.5 5.5v9a5.5 5.5 0 0 1-5.5 5.5h-9A5.5 5.5 0 0 1 2 16.5v-9A5.5 5.5 0 0 1 7.5 2z" },
                    { label: "LinkedIn", path: "M16 8a6 6 0 0 1 6 6v7h-4v-7a2 2 0 0 0-2-2 2 2 0 0 0-2 2v7h-4v-7a6 6 0 0 1 6-6zM2 9h4v12H2zM4 6a2 2 0 1 0 0-4 2 2 0 0 0 0 4z" },
                  ].map(({ label, path }) => (
                    <a
                      key={label}
                      href="#"
                      aria-label={label}
                      className="w-9 h-9 flex items-center justify-center rounded-full transition duration-200 hover:opacity-70"
                      style={{ border: "1px solid rgba(239,233,222,0.11)", color: MUTED }}
                    >
                      <svg xmlns="http://www.w3.org/2000/svg" width="14" height="14" viewBox="0 0 24 24" fill="none"
                        stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round">
                        <path d={path} />
                      </svg>
                    </a>
                  ))}
                </div>
              </div>

              {/* Platform */}
              <div>
                <p className="text-[13px] font-medium mb-4"
                  style={{ color: "rgba(239,233,222,0.62)" }}>Platform</p>
                <ul className="flex flex-col gap-3">
                  {[["Feed", "/feed"], ["Gallery", "/gallery"], ["Hiring", "/hiring"], ["Artists", "/hiring"]].map(([l, h]) => (
                    <li key={l}>
                      <Link href={h} className="text-[13px] transition-colors duration-200 hover:text-[#EFE9DE]" style={{ color: MUTED }}>
                        {l}
                      </Link>
                    </li>
                  ))}
                </ul>
              </div>

              {/* Company */}
              <div>
                <p className="text-[13px] font-medium mb-4"
                  style={{ color: "rgba(239,233,222,0.62)" }}>Company</p>
                <ul className="flex flex-col gap-3">
                  {[["About", "/about"], ["Blog", "#"], ["Careers", "#"], ["Press", "#"]].map(([l, h]) => (
                    <li key={l}>
                      <Link href={h} className="text-[13px] transition-colors duration-200 hover:text-[#EFE9DE]" style={{ color: MUTED }}>
                        {l}
                      </Link>
                    </li>
                  ))}
                </ul>
              </div>

              {/* Legal */}
              <div>
                <p className="text-[13px] font-medium mb-4"
                  style={{ color: "rgba(239,233,222,0.62)" }}>Legal</p>
                <ul className="flex flex-col gap-3">
                  {[
                    ["Privacy Policy",            "/privacy"],
                    ["Terms of Service",          "/terms"],
                    ["Refund & Cancellation",     "/refund"],
                    ["Shipping & Delivery",       "/shipping"],
                    ["Artists Agreement",         "/artists-agreement"],
                    ["Client Agreement",          "/client-agreement"],
                  ].map(([l, h]) => (
                    <li key={l}>
                      <Link href={h} className="text-[13px] transition-colors duration-200 hover:text-[#EFE9DE]" style={{ color: MUTED }}>
                        {l}
                      </Link>
                    </li>
                  ))}
                </ul>
              </div>

              {/* Support */}
              <div>
                <p className="text-[13px] font-medium mb-4"
                  style={{ color: "rgba(239,233,222,0.62)" }}>Support</p>
                <ul className="flex flex-col gap-3">
                  {[
                    ["Help & Support", "/help"],
                    ["Contact Us",     "/contact"],
                  ].map(([l, h]) => (
                    <li key={l}>
                      <Link href={h} className="text-[13px] transition-colors duration-200 hover:text-[#EFE9DE]" style={{ color: MUTED }}>
                        {l}
                      </Link>
                    </li>
                  ))}
                </ul>
              </div>
            </div>
          </RevealFade>

          {/* Bottom bar */}
          <div
            className="flex flex-col sm:flex-row items-center justify-between gap-3 pt-8"
            style={{ borderTop: "1px solid rgba(239,233,222,0.08)" }}
          >
            <p className="text-xs" style={{ color: "rgba(239,233,222,0.34)" }}>
              © {new Date().getFullYear()} Ortists. All rights reserved.
            </p>
            <p className="text-xs" style={{ color: "rgba(239,233,222,0.34)" }}>
              Built for creators, by creators.
            </p>
          </div>
        </div>
      </footer>
    </div>
  );
}
