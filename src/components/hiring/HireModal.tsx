"use client";

import { useUser } from "@clerk/nextjs";
import { ChevronRight, ImagePlus, Loader2, X } from "lucide-react";
import { useRouter } from "next/navigation";
import { useEffect, useRef, useState } from "react";
import type { Artist } from "@/lib/hiringData";
import WallPreview from "@/components/ui/WallPreview";
import { CANVAS_CATEGORIES, CUSTOM_INCHES, artistSizePrice, categoryById, framePrice, sizeLabel } from "@/lib/canvasSizes";
import { withPlatformFee } from "@/lib/pricing";
import { firstImage } from "@/lib/imageUrl";

interface Props {
  artist: Artist;
  artistClerkId?: string;
  onClose: () => void;
}

const INTENDED_USE_OPTIONS = [
  "Personal", "Social Media", "Brand / Business",
  "Advertising", "Editorial", "Commercial Product",
];

function SectionLabel({ label, optional }: { label: string; optional?: boolean }) {
  return (
    <div className="flex items-center gap-2">
      <p className="text-[10px] font-semibold" style={{ color: "var(--text-4)" }}>{label}</p>
      {optional && <span className="text-[10px]" style={{ color: "var(--text-6)" }}>optional</span>}
    </div>
  );
}

function Field({ innerLabel, hint, children }: { innerLabel?: string; hint?: string; children: React.ReactNode }) {
  return (
    <div className="hire-field px-4 py-3 flex flex-col gap-1.5">
      {innerLabel && (
        <p className="text-[10px] font-medium" style={{ color: "var(--text-5)" }}>{innerLabel}</p>
      )}
      {children}
      {hint && <p className="text-[11px] mt-0.5" style={{ color: "var(--text-6)" }}>{hint}</p>}
    </div>
  );
}

export default function HireModal({ artist, artistClerkId, onClose }: Props) {
  const { user } = useUser();
  const router   = useRouter();

  const [brief, setBrief]             = useState("");
  const [description, setDescription] = useState("");
  const [deliverables, setDeliverables] = useState("");
  const [deadlineType, setDeadlineType] = useState<"specific" | "flexible">("specific");
  const [deadline, setDeadline]       = useState("");
  const [intendedUse, setIntendedUse] = useState<string[]>([]);
  const [refInput, setRefInput]       = useState("");
  const [references, setReferences]   = useState<string[]>([]);
  const [uploadingRefs, setUploadingRefs] = useState(false);
  const refFileInput                  = useRef<HTMLInputElement>(null);
  const [budget, setBudget]           = useState("");
  // Canvas size (inches). Listed sizes come from the price sheet; custom = any W × H.
  const [sizeW, setSizeW]             = useState<number | null>(null);
  const [sizeH, setSizeH]             = useState<number | null>(null);
  const [sizeCat, setSizeCat]         = useState("square"); // canvas shape tab
  const [withFrame, setWithFrame]     = useState(true);  // floating frame is optional
  // Artist's own price per size (Edit Profile → Pricing). Missing size = quote.
  const [sizePrices, setSizePrices]   = useState<Record<string, number>>({});

  useEffect(() => {
    if (!artistClerkId) return;
    let cancelled = false;
    fetch(`/api/profiles?username=${encodeURIComponent(artistClerkId)}`)
      .then(r => r.json())
      .then(({ profile }) => { if (!cancelled) setSizePrices(profile?.size_prices ?? {}); })
      .catch(() => {});
    return () => { cancelled = true; };
  }, [artistClerkId]);
  // The artist's own posts, shown as their portfolio
  const [works, setWorks]             = useState<{ id: string; title: string; image_url: string }[]>([]);
  const [worksLoading, setWorksLoading] = useState(!!artistClerkId);

  useEffect(() => {
    if (!artistClerkId) return;
    let cancelled = false;
    fetch(`/api/posts?userId=${encodeURIComponent(artistClerkId)}&limit=24`)
      .then(r => r.json())
      .then(({ posts }) => { if (!cancelled) setWorks(posts ?? []); })
      .catch(() => {})
      .finally(() => { if (!cancelled) setWorksLoading(false); });
    return () => { cancelled = true; };
  }, [artistClerkId]);
  const [activeTab, setActiveTab]     = useState<"portfolio" | "reviews">("portfolio");
  const [loading, setLoading]         = useState(false);
  const [error, setError]             = useState("");

  function toggleUse(u: string) {
    setIntendedUse(prev => prev.includes(u) ? prev.filter(x => x !== u) : [...prev, u]);
  }

  function addRef() {
    const val = refInput.trim();
    if (val) { setReferences(prev => [...prev, val]); setRefInput(""); }
  }

  // Reference images: upload to storage and keep the URL alongside pasted links,
  // so the artist receives them in the same References list.
  async function uploadRefImages(files: FileList | null) {
    if (!files || files.length === 0) return;
    setUploadingRefs(true);
    setError("");
    try {
      for (const file of Array.from(files).slice(0, 6)) {
        if (!file.type.startsWith("image/")) continue;
        const form = new FormData();
        form.append("file", file);
        // Must be a bucket that returns a link: the private "message-media" bucket
        // only returns a storage path, which needs a conversation to open — and
        // there is no conversation yet when a hire request is being written.
        form.append("bucket", "post-media");
        const res = await fetch("/api/upload", { method: "POST", body: form });
        const { url, error: upErr } = await res.json().catch(() => ({} as { url?: string; error?: string }));
        if (!res.ok || !url) throw new Error(upErr ?? `Could not upload ${file.name}`);
        setReferences(prev => [...prev, url as string]);
      }
    } catch (err) {
      setError(err instanceof Error ? err.message : "Image upload failed");
    } finally {
      setUploadingRefs(false);
      if (refFileInput.current) refFileInput.current.value = "";
    }
  }

  // Listed sizes have a fixed price; only a custom (unlisted) size goes to the
  // artist as a quote request with the client's own budget.
  const sizePicked   = !!(sizeW && sizeH);
  // Client-facing artwork price for the picked size: the artist's own price for
  // it + platform fee. null when the artist hasn't priced that size.
  const sizeArtPrice = sizePicked ? artistSizePrice(sizePrices, sizeCat, sizeW!, sizeH!) : null;
  const clientArtPrice = sizeArtPrice !== null ? withPlatformFee(sizeArtPrice) : null;
  // Quote request = a size we don't list, or one the artist hasn't priced
  const isCustomSize = sizePicked && clientArtPrice === null;
  const sizeFrame    = sizePicked && withFrame ? framePrice(sizeW!, sizeH!, sizeCat) : null;
  const fixedPrice   = clientArtPrice !== null ? clientArtPrice + (sizeFrame?.price ?? 0) : null;

  const isImageRef = (r: string) => /\.(png|jpe?g|gif|webp|avif|svg)(\?|$)/i.test(r) || /\/message-media\//.test(r);

  async function handleSubmit() {
    if (!user) return;
    if (!sizePicked) {
      setError("Please choose a canvas size.");
      return;
    }
    if (isCustomSize && !(Number(budget) > 0)) {
      setError("Enter your budget for this custom size.");
      return;
    }
    if (deadlineType === "specific" && !deadline) {
      setError("Please set a project deadline.");
      return;
    }
    setLoading(true);
    setError("");
    try {
      const submitFrame = sizeW && sizeH && withFrame ? framePrice(sizeW, sizeH, sizeCat) : null;
      const sizeLine = sizeW && sizeH
        ? `Canvas size: ${categoryById(sizeCat).label} ${sizeLabel(sizeW, sizeH)}` + (submitFrame
            ? ` (floating frame ₹${submitFrame.price.toLocaleString("en-IN")}${submitFrame.exact ? "" : ", approx."})`
            : categoryById(sizeCat).frameable ? " (no frame — artwork only)" : " (sold without a frame)")
        : "";
      const fullDesc = [brief, description, sizeLine, deliverables ? `Deliverables: ${deliverables}` : "", references.length ? `References:\n${references.join("\n")}` : ""].filter(Boolean).join("\n\n");
      const res = await fetch("/api/hire-requests", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          client_id:           user.id,
          client_name:         user.fullName ?? user.username ?? null,
          client_avatar:       user.imageUrl ?? null,
          artist_id:           artist.id,
          artist_clerk_id:     artistClerkId ?? null,
          artist_name:         artist.name,
          artist_avatar:       artist.avatar,
          artist_location:     artist.location,
          artist_rating:       artist.rating,
          project_title:       `Custom artwork — ${artist.name}`,
          project_description: fullDesc || null,
          // Listed size → its fixed price; custom size → the client's budget
          budget:              isCustomSize ? Number(budget) : fixedPrice,
          // Structured canvas size + framing choice (migration 015)
          canvas_width_in:     sizeW ?? null,
          canvas_height_in:    sizeH ?? null,
          with_frame:          sizeW && sizeH ? !!submitFrame : null,
          frame_price:         submitFrame?.price ?? null,
          deadline:            deadlineType === "specific" ? deadline || null : null,
          priority:            "High",
        }),
      });
      const json = await res.json();
      if (!res.ok) throw new Error(json.error ?? "Failed to create request");
      router.push(`/hiring/projects/${json.request.id}`);
    } catch (err) {
      setError(err instanceof Error ? err.message : "Something went wrong");
      setLoading(false);
    }
  }

  // Estimated stats from artist data
  const followersNum = parseInt(artist.followers.replace(/[^0-9]/g, "")) * (artist.followers.includes("k") ? 1000 : 1);
  const reviewCount  = Math.max(5, Math.round(followersNum / 500));
  const projectCount = Math.max(8, Math.round(followersNum / 300));

  // The artist's real works (image posts only), newest first
  const portfolio = works
    .map(p => ({ id: p.id, title: p.title, src: firstImage(p.image_url) }))
    .filter(w => w.src && !/\.(mp4|webm|mov|avi|mkv|ogv)(\?|$)/i.test(w.src));
  // Hero: the artist's banner, else their latest work — never a stock photo
  const heroImg = artist.cover || portfolio[0]?.src || "";
  // Wall preview shows one of their actual pieces
  const previewImg = portfolio[0]?.src || artist.cover || "";

  return (
    <div className="flex h-full w-full">

      {/* ── Left panel: Artist profile ── */}
      <div
        className="hidden lg:flex flex-col overflow-y-auto shrink-0"
        style={{ width: 500, background: "var(--bg-raised)", scrollbarWidth: "none" }}
      >
        {/* Hero artwork */}
        <div className="relative shrink-0" style={{ height: 340, background: "var(--buy-bg)" }}>
          {heroImg && (
            // eslint-disable-next-line @next/next/no-img-element
            <img src={heroImg} alt={artist.name} className="w-full h-full object-cover" draggable={false} />
          )}
          <div className="absolute inset-0" style={{ background: "linear-gradient(to bottom, transparent 35%, #080413 100%)" }} />

          {/* Available badge */}
          <div
            className="absolute top-5 left-5 flex items-center gap-1.5 px-3 py-1.5 rounded-full text-xs font-medium"
            style={{
              background:     artist.available ? "rgba(16,185,129,0.18)" : "rgba(245,158,11,0.18)",
              color:          artist.available ? "var(--positive)" : "#F59E0B",
              border:         `1px solid ${artist.available ? "rgba(16,185,129,0.35)" : "rgba(245,158,11,0.35)"}`,
              backdropFilter: "blur(8px)",
            }}
          >
            <span className="w-1.5 h-1.5 rounded-full shrink-0" style={{ background: artist.available ? "var(--positive)" : "#F59E0B" }} />
            {artist.available ? "Available now" : "Busy"}
          </div>

          {/* Artist info overlay at bottom */}
          <div className="absolute bottom-0 left-0 right-0 px-6 pb-5 flex flex-col gap-2">
            {/* eslint-disable-next-line @next/next/no-img-element */}
            <img
              src={artist.avatar}
              alt={artist.name}
              className="w-12 h-12 rounded-full object-cover"
              style={{ border: "2px solid var(--border-card)" }}
            />
            <h2 className="text-2xl font-semibold text-[var(--buy-text)] leading-tight">{artist.name}</h2>
            <p className="text-sm" style={{ color: "var(--text-3)" }}>
              {artist.location}
              {artist.price ? <> · <span style={{ color: "var(--positive)" }}>From ₹{artist.price.toLocaleString()}</span></> : ""}
            </p>
          </div>
        </div>

        {/* Bio + stats + portfolio */}
        <div className="px-6 py-5 flex flex-col gap-5">

          {/* Bio */}
          {artist.bio && (
            <p className="text-sm leading-relaxed" style={{ color: "var(--text-3)" }}>{artist.bio}</p>
          )}

          {/* Stats grid */}
          <div
            className="grid grid-cols-3 rounded-2xl overflow-hidden"
            style={{ border: "1px solid var(--border)", background: "var(--bg-card)" }}
          >
            {[
              { value: projectCount,                    label: "Projects"             },
              { value: `${artist.rating} ★`,            label: `${reviewCount} reviews` },
              { value: "< 12 h",                        label: "Response"             },
            ].map((s, i) => (
              <div
                key={i}
                className="p-4 text-center"
                style={{ borderRight: i < 2 ? "1px solid var(--border)" : "none" }}
              >
                <p className="text-lg font-semibold text-white">{s.value}</p>
                <p className="text-[11px] mt-0.5" style={{ color: "var(--text-5)" }}>{s.label}</p>
              </div>
            ))}
          </div>

          {/* Tabs */}
          <div className="flex gap-0" style={{ borderBottom: "1px solid var(--border)" }}>
            {(["portfolio", "reviews"] as const).map(t => (
              <button
                key={t}
                onClick={() => setActiveTab(t)}
                className="px-4 pb-2.5 pt-1 text-sm font-medium transition"
                style={{
                  color:        activeTab === t ? "var(--text-1)" : "var(--text-5)",
                  borderBottom: activeTab === t ? "2px solid var(--text-3)" : "2px solid transparent",
                  marginBottom: -1,
                }}
              >
                {t === "reviews" ? `Reviews (${reviewCount})` : "Portfolio"}
              </button>
            ))}
          </div>

          {/* Portfolio grid */}
          {activeTab === "portfolio" && (
            worksLoading ? (
              <div className="grid grid-cols-2 gap-2 pb-4">
                {Array.from({ length: 4 }, (_, i) => (
                  <div key={i} className="w-full rounded-xl animate-pulse" style={{ height: 148, background: "var(--bg-card)" }} />
                ))}
              </div>
            ) : portfolio.length > 0 ? (
              <div className="grid grid-cols-2 gap-2 pb-4">
                {portfolio.map(w => (
                  <a key={w.id} href={`/feed/${w.id}`} target="_blank" rel="noopener noreferrer"
                    title={w.title} className="block rounded-xl overflow-hidden transition-opacity hover:opacity-85">
                    {/* eslint-disable-next-line @next/next/no-img-element */}
                    <img
                      src={w.src}
                      alt={w.title}
                      className="w-full object-cover"
                      style={{ height: 148 }}
                      draggable={false}
                    />
                  </a>
                ))}
              </div>
            ) : (
              <p className="text-sm text-center py-8" style={{ color: "var(--text-5)" }}>No works posted yet</p>
            )
          )}

          {activeTab === "reviews" && (
            <p className="text-sm text-center py-8" style={{ color: "var(--text-5)" }}>No reviews yet</p>
          )}
        </div>
      </div>

      {/* ── Right panel: Commission form ── */}
      <div
        className="flex-1 flex flex-col min-w-0 overflow-y-auto relative"
        style={{ background: "var(--bg-raised)", borderLeft: "1px solid var(--border)", scrollbarWidth: "none" }}
      >
        {/* Close button */}
        <button
          onClick={onClose}
          className="absolute top-5 right-5 z-10 w-8 h-8 rounded-full flex items-center justify-center transition-opacity hover:opacity-70"
          style={{ background: "var(--bg-subtle)", color: "var(--text-3)" }}
        >
          <X size={15} />
        </button>

        {/* Form body */}
        <div className="flex-1 px-8 pt-8 pb-6 flex flex-col gap-8 max-w-lg mx-auto w-full">

          {/* Heading */}
          <div className="flex flex-col gap-2">
            <p className="text-[10px] font-semibold" style={{ color: "var(--text-1)" }}>Hire request</p>
            <h1 className="text-4xl font-semibold leading-snug" style={{ color: "var(--text-1)" }}>
              Custom artwork<br />
              <em style={{ color: "var(--text-1)", fontStyle: "italic" }}>{artist.name}</em>
            </h1>
            <p className="text-sm" style={{ color: "var(--text-5)" }}>
              I want a beautiful mountain landscape with a river, trees and a sunset. The artwork should have a peaceful and natural feel.
            </p>
          </div>

          {/* BRIEF */}
          <div className="flex flex-col gap-3">
            <SectionLabel label="BRIEF" />
            <Field innerLabel="SUMMARY" hint="A short headline for what you need">
              <textarea
                value={brief}
                onChange={e => setBrief(e.target.value)}
                placeholder="e.g. Landscape painting in watercolor, portrait in oil, abstract artwork in acrylic, traditional Indian art in mixed media…"
                rows={3}
                className="w-full bg-transparent text-sm outline-none resize-none"
                style={{ color: "var(--text-2)", caretColor: "var(--text-1)" }}
              />
            </Field>
            <Field innerLabel="DETAILS" hint="The more context you give, the better the proposal">
              <textarea
                value={description}
                onChange={e => setDescription(e.target.value)}
                placeholder="e.g. I want a beautiful mountain landscape with a river, trees and a sunset. The artwork should have a peaceful and natural feel."
                rows={4}
                className="w-full bg-transparent text-sm outline-none resize-none"
                style={{ color: "var(--text-2)", caretColor: "var(--text-1)" }}
              />
            </Field>
          </div>

          {/* DELIVERABLES */}
          <div className="flex flex-col gap-3">
            <SectionLabel label="DELIVERABLES" />
            <Field hint="e.g. 1 portrait illustration + source files (.ai, .png)">
              <textarea
                value={deliverables}
                onChange={e => setDeliverables(e.target.value)}
                placeholder="What should the artist deliver?"
                rows={2}
                className="w-full bg-transparent text-sm outline-none resize-none"
                style={{ color: "var(--text-2)", caretColor: "var(--text-1)" }}
              />
            </Field>
          </div>

          {/* DEADLINE */}
          <div className="flex flex-col gap-3">
            <SectionLabel label="DEADLINE" />
            <div className="hire-field px-4 py-3 flex flex-col gap-3">
              <div className="flex items-center gap-3 flex-wrap">
                <div className="flex rounded-xl overflow-hidden shrink-0" style={{ border: "1px solid var(--border-card)" }}>
                  {(["specific", "flexible"] as const).map(t => (
                    <button
                      key={t}
                      onClick={() => setDeadlineType(t)}
                      className="px-4 py-2 text-xs font-medium transition"
                      style={{
                        background: deadlineType === t ? "var(--buy-bg)" : "transparent",
                        color:      deadlineType === t ? "var(--buy-text)"    : "rgba(255,255,255,0.4)",
                      }}
                    >
                      {t === "specific" ? "Specific date" : "Flexible"}
                    </button>
                  ))}
                </div>
                {deadlineType === "flexible" && (
                  <p className="text-xs" style={{ color: "var(--text-5)" }}>The artist will suggest a timeline</p>
                )}
              </div>
              {deadlineType === "specific" && (
                <input
                  type="date"
                  value={deadline}
                  min={new Date().toISOString().split("T")[0]}
                  onChange={e => setDeadline(e.target.value)}
                  className="bg-transparent text-sm outline-none w-full"
                  style={{
                    color:       deadline ? "var(--text-2)" : "var(--text-5)",
                    colorScheme: "dark",
                  }}
                />
              )}
            </div>
          </div>

          {/* INTENDED USE */}
          <div className="flex flex-col gap-3">
            <SectionLabel label="INTENDED USE" />
            <div className="hire-field px-4 py-3 flex flex-wrap gap-2">
              {INTENDED_USE_OPTIONS.map(u => {
                const active = intendedUse.includes(u);
                return (
                  <button
                    key={u}
                    onClick={() => toggleUse(u)}
                    className="px-4 py-2 rounded-full text-xs font-medium transition hover:opacity-80"
                    style={{
                      background: active ? "var(--bg-muted)" : "var(--bg-card)",
                      border:     `1px solid ${active ? "var(--border-card)" : "var(--border-card)"}`,
                      color:      active ? "var(--text-1)" : "var(--text-3)",
                    }}
                  >
                    {u}
                  </button>
                );
              })}
              <p className="w-full text-[11px] mt-0.5" style={{ color: "var(--text-6)" }}>
                e.g. Home decoration, office interior, hotel, restaurant, personal gift, commercial use or book cover.
              </p>
            </div>
          </div>

          {/* CANVAS SIZE */}
          {(() => {
            const cat = categoryById(sizeCat);
            const sizes = cat.sizes;
            const isPicked = (w: number, h: number) => sizeW === w && sizeH === h;
            const picked = !!(sizeW && sizeH);
            // null for shapes sold without a frame (circle, panoramic)
            const frame = sizeW && sizeH ? framePrice(sizeW, sizeH, sizeCat) : null;
            const isListed = picked && sizes.some(s => s.w === sizeW && s.h === sizeH);
            const estimate = fixedPrice;
            const pill = (active: boolean) => ({
              background: active ? "var(--bg-muted)" : "rgba(255,255,255,0.04)",
              border:     `1px solid ${active ? "var(--bg-muted)" : "rgba(255,255,255,0.1)"}`,
              color:      active ? "var(--text-1)" : "rgba(255,255,255,0.55)",
            });
            const selectStyle = {
              background: "rgba(255,255,255,0.06)", border: "1px solid rgba(255,255,255,0.12)",
              color: "rgba(255,255,255,0.82)", colorScheme: "dark" as const,
            };
            // Native <option>s don't inherit the select's colours — without this the
            // browser paints them white-on-white in the popup list.
            const optStyle = { background: "var(--bg-raised)", color: "#ffffff" };
            return (
              <div className="flex flex-col gap-3">
                <SectionLabel label="CANVAS SIZE" />
                <div className="hire-field px-4 py-3 flex flex-col gap-3">
                  {/* Canvas shape tabs */}
                  <div className="flex gap-1.5 overflow-x-auto pb-1" style={{ scrollbarWidth: "none" }}>
                    {CANVAS_CATEGORIES.map(c => (
                      <button
                        key={c.id}
                        onClick={() => { setSizeCat(c.id); setSizeW(null); setSizeH(null); }}
                        className="shrink-0 px-3 py-1.5 rounded-lg text-[11px] font-semibold transition"
                        style={{
                          background: sizeCat === c.id ? "var(--buy-bg)" : "rgba(255,255,255,0.04)",
                          color:      sizeCat === c.id ? "var(--buy-text)" : "rgba(255,255,255,0.5)",
                          border:     `1px solid ${sizeCat === c.id ? "var(--text-3)" : "rgba(255,255,255,0.08)"}`,
                        }}
                      >
                        {c.label}
                      </button>
                    ))}
                  </div>
                  {!cat.frameable && (
                    <p className="text-[11px] -mt-1" style={{ color: "var(--text-5)" }}>
                      {cat.label} canvases are sold without a frame.
                    </p>
                  )}
                  <div className="flex flex-wrap gap-2">
                    {sizes.map(s => (
                      <button
                        key={`${s.w}x${s.h}`}
                        onClick={() => { setSizeW(s.w); setSizeH(s.h); }}
                        className="px-4 py-2 rounded-full text-xs font-medium transition hover:opacity-80"
                        style={pill(isPicked(s.w, s.h))}
                        title={s.note}
                      >
                        {sizeLabel(s.w, s.h)}
                        {(() => {
                          const p = artistSizePrice(sizePrices, sizeCat, s.w, s.h);
                          return (
                            <span className="block text-[10px] font-medium mt-0.5" style={{ color: p ? "var(--positive)" : "var(--text-5)" }}>
                              {p ? `₹${withPlatformFee(p).toLocaleString("en-IN")}` : "Quote"}
                            </span>
                          );
                        })()}
                      </button>
                    ))}
                  </div>

                  {/* Custom size */}
                  <div className="flex items-center gap-2 flex-wrap">
                    <span className="text-xs font-medium" style={{ color: "var(--text-4)" }}>Custom:</span>
                    <select value={sizeW ?? ""} onChange={e => setSizeW(Number(e.target.value) || null)}
                      className="px-3 py-1.5 rounded-full text-xs outline-none" style={selectStyle}>
                      <option value="" style={optStyle}>W</option>
                      {CUSTOM_INCHES.map(n => <option key={n} value={n} style={optStyle}>{n}&quot;</option>)}
                    </select>
                    <span className="text-xs" style={{ color: "var(--text-5)" }}>×</span>
                    <select value={sizeH ?? ""} onChange={e => setSizeH(Number(e.target.value) || null)}
                      className="px-3 py-1.5 rounded-full text-xs outline-none" style={selectStyle}>
                      <option value="" style={optStyle}>H</option>
                      {CUSTOM_INCHES.map(n => <option key={n} value={n} style={optStyle}>{n}&quot;</option>)}
                    </select>
                    {sizeW && sizeH && (
                      <button onClick={() => { setSizeW(null); setSizeH(null); }} className="text-[11px]" style={{ color: "var(--text-5)" }}>
                        Clear
                      </button>
                    )}
                  </div>

                  {/* Price for the chosen size */}
                  {sizeW && sizeH && (
                    <div className="flex flex-col gap-2 pt-2" style={{ borderTop: "1px solid var(--border)" }}>
                      <div className="flex items-center justify-between text-xs">
                        <span style={{ color: "var(--text-4)" }}>Artwork · {sizeLabel(sizeW, sizeH)}</span>
                        <span className="font-medium text-white">
                          {clientArtPrice !== null ? `₹${clientArtPrice.toLocaleString("en-IN")}` : "Quote"}
                        </span>
                      </div>
                      {/* Floating frame is optional — untick to get the artwork only */}
                      {frame ? (<>
                      <label className="flex items-center justify-between text-xs cursor-pointer select-none">
                        <span className="flex items-center gap-2" style={{ color: "var(--text-4)" }}>
                          <input
                            type="checkbox"
                            checked={withFrame}
                            onChange={e => setWithFrame(e.target.checked)}
                            className="w-3.5 h-3.5 rounded accent-[var(--text-1)]"
                          />
                          Floating frame · {sizeLabel(sizeW, sizeH)}{frame.exact ? "" : " (approx.)"}
                        </span>
                        <span className="font-medium" style={{ color: withFrame ? "var(--text-1)" : "var(--text-5)", textDecoration: withFrame ? "none" : "line-through" }}>
                          ₹{frame.price.toLocaleString("en-IN")}
                        </span>
                      </label>
                      {!withFrame && (
                        <p className="text-[11px] -mt-1" style={{ color: "var(--text-5)" }}>
                          Artwork only — no frame included.
                        </p>
                      )}
                      </>) : (
                        <div className="flex items-center justify-between text-xs">
                          <span style={{ color: "var(--text-4)" }}>Frame</span>
                          <span style={{ color: "var(--text-5)" }}>Not available for {cat.label.toLowerCase()} canvas</span>
                        </div>
                      )}
                      {estimate !== null ? (
                        <div className="flex items-center justify-between text-sm pt-1">
                          <span className="font-medium" style={{ color: "var(--text-2)" }}>Price</span>
                          <span className="font-semibold" style={{ color: "var(--positive)" }}>₹{estimate.toLocaleString("en-IN")}</span>
                        </div>
                      ) : (
                        <p className="text-[11px]" style={{ color: "var(--text-4)" }}>
                          {isListed
                            ? "The artist hasn't set a price for this size yet — enter your budget below and they'll send a quote."
                            : "Custom size — enter your budget below; the artist will send a quote."}
                        </p>
                      )}
                    </div>
                  )}
                </div>

                {/* How it'd look on a wall at that size */}
                {sizeW && sizeH && previewImg && (
                  <WallPreview imageUrl={previewImg} dimensions={`${sizeW} x ${sizeH} in`} />
                )}
              </div>
            );
          })()}

          {/* REFERENCES */}
          <div className="flex flex-col gap-3">
            <SectionLabel label="REFERENCES" />
            <Field hint="e.g. Upload an inspiration image, share a website URL. This will help the artist understand your expectations.">
              <div className="flex items-center gap-3">
                <input
                  value={refInput}
                  onChange={e => setRefInput(e.target.value)}
                  onKeyDown={e => e.key === "Enter" && (e.preventDefault(), addRef())}
                  placeholder="https://..."
                  className="flex-1 min-w-0 bg-transparent text-sm outline-none"
                  style={{ color: "var(--text-2)", caretColor: "var(--text-1)" }}
                />
                <button
                  onClick={addRef}
                  className="text-xs font-semibold shrink-0 px-3 py-1.5 rounded-lg transition hover:opacity-80"
                  style={{ background: "var(--bg-muted)", color: "var(--text-1)", border: "1px solid var(--border-card)" }}
                >
                  + Add
                </button>
                {/* Upload reference images (up to 6 at a time) */}
                <input
                  ref={refFileInput}
                  type="file"
                  accept="image/*"
                  multiple
                  className="hidden"
                  onChange={e => uploadRefImages(e.target.files)}
                />
                <button
                  type="button"
                  onClick={() => refFileInput.current?.click()}
                  disabled={uploadingRefs}
                  title="Upload reference images"
                  className="flex items-center gap-1.5 text-xs font-semibold shrink-0 px-3 py-1.5 rounded-lg transition hover:opacity-80 disabled:opacity-50"
                  style={{ background: "var(--bg-card)", color: "var(--text-2)", border: "1px solid var(--border-card)" }}
                >
                  {uploadingRefs ? <Loader2 size={13} className="animate-spin" /> : <ImagePlus size={13} />}
                  {uploadingRefs ? "Uploading…" : "Upload"}
                </button>
              </div>

              {references.length > 0 && (
                <div className="flex flex-col gap-2 pt-2">
                  {/* Image references as thumbnails */}
                  {references.some(isImageRef) && (
                    <div className="flex flex-wrap gap-2">
                      {references.map((r, i) => isImageRef(r) && (
                        <div key={i} className="relative group w-16 h-16 rounded-lg overflow-hidden" style={{ border: "1px solid var(--border-card)" }}>
                          {/* eslint-disable-next-line @next/next/no-img-element */}
                          <img src={r} alt={`Reference ${i + 1}`} className="w-full h-full object-cover" />
                          <button
                            type="button"
                            onClick={() => setReferences(prev => prev.filter((_, j) => j !== i))}
                            aria-label="Remove image"
                            className="absolute top-0.5 right-0.5 w-5 h-5 rounded-full flex items-center justify-center opacity-0 group-hover:opacity-100 transition-opacity"
                            style={{ background: "rgba(0,0,0,0.7)" }}
                          >
                            <X size={10} color="#fff" />
                          </button>
                        </div>
                      ))}
                    </div>
                  )}
                  {/* Link references */}
                  {references.map((r, i) => !isImageRef(r) && (
                    <div key={i} className="flex items-center gap-2 text-xs" style={{ color: "var(--text-1)" }}>
                      <span className="flex-1 truncate">{r}</span>
                      <button onClick={() => setReferences(prev => prev.filter((_, j) => j !== i))} style={{ color: "var(--text-5)" }}>
                        <X size={11} />
                      </button>
                    </div>
                  ))}
                </div>
              )}
            </Field>
          </div>

          {/* BUDGET — only for custom sizes we don't list (listed sizes have a fixed price) */}
          {isCustomSize && (
          <div className="flex flex-col gap-3">
            <SectionLabel label="BUDGET" />
            <Field hint="Your budget for this custom size — the artist replies with a quote">
              <div className="flex items-center gap-2">
                <span className="text-sm font-medium" style={{ color: "var(--text-5)" }}>₹</span>
                <input
                  type="number"
                  value={budget}
                  onChange={e => setBudget(e.target.value)}
                  placeholder="Enter your budget"
                  className="flex-1 bg-transparent text-sm outline-none"
                  style={{ color: "var(--text-2)", caretColor: "var(--text-1)" }}
                />
              </div>
            </Field>
          </div>
          )}
        </div>

        {/* ── Sticky footer ── */}
        <div
          className="sticky bottom-0 px-8 py-4 flex items-center justify-between gap-4"
          style={{
            background:    "var(--bg-raised)",
            borderTop:     "1px solid var(--border)",
            backdropFilter: "blur(12px)",
          }}
        >
          <p className="text-xs" style={{ color: "var(--text-6)" }}>
            No payment yet. The artist responds with a proposal.
          </p>
          <div className="flex flex-col items-end gap-1.5 shrink-0">
            {error && <p className="text-xs" style={{ color: "#F87171" }}>{error}</p>}
            <button
              onClick={handleSubmit}
              disabled={loading}
              className="flex items-center gap-2 px-6 py-3 rounded-xl text-sm font-semibold text-[var(--buy-text)] transition hover:opacity-90 active:scale-95 disabled:opacity-50"
              style={{ background: "var(--buy-bg)" }}
            >
              {loading ? "Sending…" : "Send hire request"}
              {!loading && <ChevronRight size={15} />}
            </button>
          </div>
        </div>
      </div>
    </div>
  );
}
