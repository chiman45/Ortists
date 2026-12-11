"use client";

import Link from "next/link";
import { useRouter } from "next/navigation";
import { useUser } from "@clerk/nextjs";
import { useEffect } from "react";
import PublicNav from "@/components/layout/PublicNav";
import GalleryWall from "@/components/landing/GalleryWall";
import FlipStack from "@/components/landing/FlipStack";
import AssembleGrid, { type Tile } from "@/components/landing/AssembleGrid";
import HireSearch from "@/components/landing/HireSearch";
import { WALL, STACK, FEATURE } from "@/lib/landingArt";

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
    <div style={{ background: BG, color: INK, overflowX: "clip" }}>
      <PublicNav />

      {/* ═══════════ HERO: the wall ═══════════ */}
      <section
        className="relative flex flex-col"
        style={{
          minHeight: "100svh",
          background: "radial-gradient(120% 75% at 50% 45%, #1B1916 0%, #0E0D0C 72%)",
        }}
      >
        <div className="wrap text-center pt-[clamp(104px,15vh,152px)]">
          <p className="t-label" style={{ color: MUTED }}>(A gallery for living artists)</p>
          <h1 className="t-h1 mt-5 mx-auto max-w-[18ch]" style={{ color: INK }}>
            Where artists show their work, sell it and <span className="t-serif">get hired</span>
          </h1>
        </div>

        <div className="flex-1 flex items-center mt-6">
          <GalleryWall paintings={WALL} />
        </div>

        {/* Skirting line: where the wall meets the floor */}
        <div aria-hidden style={{ height: 1, background: "rgba(239,233,222,0.07)" }} />

        <div className="wrap flex flex-col sm:flex-row items-center justify-between gap-5 py-[clamp(20px,4vh,36px)]">
          <p className="t-small text-center sm:text-left" style={{ color: MUTED }}>
            Hire an artist, buy an original, or show your own work.
          </p>
          <div className="flex flex-wrap items-center justify-center gap-3">
            <Link href="/hiring"
              className="inline-flex items-center h-11 px-5 t-small font-medium transition-opacity duration-150 hover:opacity-90"
              style={{ borderRadius: "var(--radius-ui)", background: GILT, color: "#161513" }}>
              Hire an artist
            </Link>
            <Link href="/login?mode=signup"
              className="inline-flex items-center h-11 px-5 t-small font-medium transition-colors duration-150 hover:bg-[rgba(239,233,222,0.06)]"
              style={{ borderRadius: "var(--radius-ui)", color: INK, border: "1px solid rgba(239,233,222,0.2)" }}>
              Join as an artist
            </Link>
            <Link href="/gallery"
              className="t-small underline underline-offset-4 px-2 transition-colors duration-150 hover:text-[#EFE9DE]"
              style={{ color: MUTED, textDecorationColor: "rgba(239,233,222,0.3)" }}>
              Buy original art
            </Link>
          </div>
        </div>
      </section>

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
                className="underline underline-offset-4 hover:text-[#EFE9DE]">The Met Open Access</a>.
            </p>
          </div>
        </div>
      </footer>
    </div>
  );
}
