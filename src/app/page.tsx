"use client";

import Link from "next/link";
import { useRouter } from "next/navigation";
import { useUser } from "@clerk/nextjs";
import { useEffect } from "react";
import SceneHero from "@/components/landing/SceneHero";
import LandingCursor from "@/components/landing/LandingCursor";
import FlipStack from "@/components/landing/FlipStack";
import AssembleGrid, { type Tile } from "@/components/landing/AssembleGrid";
import HireSearch from "@/components/landing/HireSearch";
import { HERO_PAINTINGS, STACK, FEATURE } from "@/lib/landingArt";

/* The landing page is always dark (a lit gallery), whatever theme the app uses */
const BG    = "#0E0D0C";
const INK   = "#EFE9DE";
const MUTED = "rgba(239,233,222,0.62)";
const GILT  = "#C8A15F";

const TILES: Tile[] = [
  {
    key: "hire",
    index: "01 Commission",
    title: "Hire artists",
    body: (
      <>
        <p style={{ color: INK }}>A wall is not just a wall. It is a feeling waiting to be painted.</p>
        <p className="mt-3">Bring life, warmth and emotion into your home with original handmade artwork by artists from across India and beyond.</p>
      </>
    ),
    extra: <HireSearch />,
    cta: { label: "Explore artists", href: "/hiring", primary: true },
    painting: FEATURE.hire,
    paintingHeight: "clamp(240px, 34vw, 540px)",
    span: "lg:col-span-7 lg:row-span-2",
    scatter: [-260, 140, -5],
  },
  {
    key: "feed",
    index: "02 Discover",
    title: "Creative feed",
    body: <p>Discover artwork, stories and creative projects from artists around the world.</p>,
    cta: { label: "Enter the feed", href: "/feed" },
    painting: FEATURE.feed,
    span: "lg:col-span-5",
    scatter: [220, -120, 6],
  },
  {
    key: "gallery",
    index: "03 Collect",
    title: "Gallery",
    body: <p>Buy original artwork directly from the artists who made it.</p>,
    cta: { label: "Visit the gallery", href: "/gallery" },
    painting: FEATURE.gallery,
    span: "lg:col-span-5",
    scatter: [300, 180, -4],
  },
  {
    key: "profile",
    index: "04 Grow",
    title: "Create your profile",
    body: (
      <>
        <p style={{ color: INK }}>Your art deserves to be seen, valued and hired.</p>
        <p className="mt-3">Build a portfolio, share your journey and let people find your work.</p>
      </>
    ),
    cta: { label: "Join as an artist", href: "/login?mode=signup", primary: true },
    painting: FEATURE.profile,
    span: "lg:col-span-12",
    scatter: [-180, 220, 3],
    layout: "row",
  },
];

const FOOTER_LINKS: [string, [string, string][]][] = [
  ["Platform", [["Feed", "/feed"], ["Gallery", "/gallery"], ["Hire an artist", "/hiring"], ["About", "/about"]]],
  ["Legal", [
    ["Privacy policy", "/privacy"], ["Terms of service", "/terms"], ["Refunds and cancellation", "/refund"],
    ["Shipping and delivery", "/shipping"], ["Artists agreement", "/artists-agreement"], ["Client agreement", "/client-agreement"],
  ]],
  ["Support", [["Help", "/help"], ["Contact us", "/contact"]]],
];

export default function LandingPage() {
  const router = useRouter();
  const { isLoaded, isSignedIn } = useUser();

  // Already signed in: straight to the app. Skipped on localhost (npm run dev)
  // so the landing page can be worked on while signed in; the live site is unchanged.
  useEffect(() => {
    if (process.env.NODE_ENV === "development") return;
    if (isLoaded && isSignedIn) router.replace("/feed");
  }, [isLoaded, isSignedIn, router]);

  return (
    <div className="custom-cursor" style={{ background: BG, color: INK, overflowX: "clip" }}>
      <LandingCursor />

      {/* ═══════════ HERO: our gallery scene, a painting in its frame, the title ═══════════ */}
      {/* The previous hero (GalleryHall, commit 6e75ce2) is kept in components/landing */}
      <SceneHero paintings={HERO_PAINTINGS} />

      {/* ═══════════ FLIP STACK ═══════════ */}
      <FlipStack paintings={STACK} />

      {/* ═══════════ WHAT YOU CAN DO: tiles assemble ═══════════ */}
      <section style={{ paddingBlock: "var(--section-y)" }}>
        <div className="wrap">
          <div className="grid lg:grid-cols-12 gap-6 mb-[clamp(48px,7vw,88px)]">
            <p className="t-label lg:col-span-3 pt-3" style={{ color: MUTED }}>(Four rooms)</p>
            <h2 className="t-h1 lg:col-span-9 max-w-[16ch]">
              Show it, sell it, or have one <span className="t-serif">made for you</span>
            </h2>
          </div>
          <AssembleGrid tiles={TILES} />
        </div>
      </section>

      {/* ═══════════ FOOTER ═══════════ */}
      <footer style={{ background: "#080807", borderTop: "1px solid rgba(239,233,222,0.08)" }}>
        <div className="wrap pt-[clamp(72px,10vw,128px)] pb-10">
          <div className="grid grid-cols-2 lg:grid-cols-12 gap-10">
            <div className="col-span-2 lg:col-span-6">
              <p className="t-display select-none" style={{ color: "rgba(239,233,222,0.9)" }}>
                Ortists<span className="t-serif" style={{ color: GILT }}>.</span>
              </p>
              <p className="t-body mt-6 max-w-[34ch]" style={{ color: MUTED }}>
                A place for artists to show their work, sell it and get hired.
              </p>
            </div>
            {FOOTER_LINKS.map(([heading, links]) => (
              <div key={heading} className="lg:col-span-2">
                <p className="t-label mb-5" style={{ color: "rgba(239,233,222,0.5)" }}>{heading}</p>
                <ul className="flex flex-col gap-3">
                  {links.map(([label, href]) => (
                    <li key={label}>
                      <Link href={href} className="t-small transition-colors duration-150 hover:text-[#EFE9DE]" style={{ color: MUTED }}>
                        {label}
                      </Link>
                    </li>
                  ))}
                </ul>
              </div>
            ))}
          </div>

          <div className="flex flex-col md:flex-row justify-between gap-3 mt-20 pt-8 t-small"
            style={{ borderTop: "1px solid rgba(239,233,222,0.08)", color: "rgba(239,233,222,0.42)" }}>
            <p>© {new Date().getFullYear()} Ortists</p>
            <p>
              Paintings on this page are public domain, from{" "}
              <a href="https://www.metmuseum.org/hubs/open-access" target="_blank" rel="noreferrer"
                className="underline underline-offset-4 hover:text-[#EFE9DE]">The Met Open Access</a>{" "}and{" "}
              <a href="https://commons.wikimedia.org" target="_blank" rel="noreferrer"
                className="underline underline-offset-4 hover:text-[#EFE9DE]">Wikimedia Commons</a>.
            </p>
          </div>
        </div>
      </footer>
    </div>
  );
}
