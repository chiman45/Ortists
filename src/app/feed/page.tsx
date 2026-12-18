"use client";

import MasonryGrid from "@/components/feed/MasonryGrid";
import StoriesRow from "@/components/feed/StoriesRow";
import BottomNav from "@/components/layout/BottomNav";
import MainHeader from "@/components/layout/MainHeader";
import Sidebar from "@/components/layout/Sidebar";
import FeedGridSkeleton from "@/components/ui/skeletons/FeedCardSkeleton";
import { type Post } from "@/lib/db/posts";
import { useUser } from "@clerk/nextjs";
import Avatar from "@/components/ui/Avatar";
import { ArrowLeft, ChevronRight, Heart, MapPin, Search, X } from "lucide-react";
import Image from "next/image";
import Link from "next/link";
import { firstImage } from "@/lib/imageUrl";
import { useEffect, useRef, useState } from "react";
import { swr } from "@/lib/clientCache";


interface SearchPost {
  id: string; title: string; image_url: string;
  likes_count: number; category: string | null;
  author_username: string; author_avatar: string | null; author_name: string;
}
interface SearchAccount {
  clerk_id: string; display_name: string | null; username: string | null;
  avatar_url: string | null; tag: string; location: string | null;
  followers_count: number; available: boolean;
}

type ResultTab = "All" | "Accounts" | "Posts";

function isQuerySafe(q: string) {
  return q.length <= 100 && /^[\w\s\-_.@#]*$/.test(q);
}

const LIKES_KEY = "ortist_last_seen_likes";

export default function FeedPage() {
  const { user } = useUser();
  const [activeTab, setActiveTab]           = useState<"Latest" | "Popular">("Latest");
  const [search, setSearch]                 = useState("");
  const [query, setQuery]                   = useState("");
  const [dbPosts, setDbPosts]               = useState<Post[]>([]);
  const [loading, setLoading]               = useState(true);
  const [searchPosts, setSearchPosts]       = useState<SearchPost[]>([]);
  const [searchAccounts, setSearchAccounts] = useState<SearchAccount[]>([]);
  const [searching, setSearching]           = useState(false);
  const [searchOpen, setSearchOpen]         = useState(false);
  const [resultTab, setResultTab]           = useState<ResultTab>("All");
  const abortRef                            = useRef<AbortController | null>(null);
  // Answers already fetched in this visit, so retyping or deleting a letter is instant
  const searchCache = useRef(new Map<string, { posts: SearchPost[]; accounts: SearchAccount[] }>());
  const inputRef                            = useRef<HTMLInputElement>(null);

  // Clear likes badge when user visits feed
  useEffect(() => {
    if (!user) return;
    fetch(`/api/stats?userId=${user.id}`)
      .then(r => r.json())
      .then(({ totalLikes }) => {
        if (totalLikes !== undefined) localStorage.setItem(LIKES_KEY, String(totalLikes));
      })
      .catch(() => {});
  }, [user]);

  function openSearch() {
    setSearchOpen(true);
    setTimeout(() => inputRef.current?.focus(), 60);
  }

  function closeSearch() {
    setSearchOpen(false);
    setSearch("");
    setQuery("");
    setSearchPosts([]);
    setSearchAccounts([]);
    setResultTab("All");
  }

  // Lock body scroll when overlay is open
  useEffect(() => {
    document.body.style.overflow = searchOpen ? "hidden" : "";
    return () => { document.body.style.overflow = ""; };
  }, [searchOpen]);

  // Debounce input → query
  useEffect(() => {
    const t = setTimeout(() => {
      const trimmed = search.trim();
      setQuery(isQuerySafe(trimmed) ? trimmed : "");
    }, 120);
    return () => clearTimeout(t);
  }, [search]);

  // Load normal feed
  useEffect(() => {
    // Last loaded posts appear instantly; a fresh copy replaces them when it arrives
    const stop = swr<{ posts?: Post[] }>("/api/posts?limit=100&offset=0", ({ posts }) => {
      // API already returns newest first — keep that order so new work shows at the top
      setDbPosts(posts ?? []);
      setLoading(false);
    });
    const giveUp = setTimeout(() => setLoading(false), 15_000);
    return () => { stop(); clearTimeout(giveUp); };
  }, []);

  // Latest = newest first (API order); Popular = most liked, ties broken by newest
  const shownPosts = activeTab === "Popular"
    ? [...dbPosts].sort((a, b) => (b.likes_count ?? 0) - (a.likes_count ?? 0))
    : dbPosts;

  // Search
  useEffect(() => {
    abortRef.current?.abort();
    if (!query) { setSearchPosts([]); setSearchAccounts([]); setSearching(false); return; }

    const key = query.toLowerCase();
    const cached = searchCache.current.get(key);
    if (cached) { setSearchPosts(cached.posts); setSearchAccounts(cached.accounts); setSearching(false); return; }

    // Show matches from the posts already on this page straight away…
    const local = dbPosts
      .filter(p => `${p.title ?? ""} ${p.category ?? ""}`.toLowerCase().includes(key))
      .slice(0, 24)
      .map(p => ({
        id: p.id, title: p.title, image_url: p.image_url, likes_count: p.likes_count ?? 0, category: p.category ?? null,
        author_username: p.author_username, author_avatar: p.author_avatar ?? null, author_name: p.author_name,
      }));
    setSearchPosts(local);
    setSearchAccounts(prev => prev.filter(a => `${a.display_name ?? ""} ${a.username ?? ""} ${a.tag ?? ""}`.toLowerCase().includes(key)));

    // …then replace them with the full answer from the server
    const ctrl = new AbortController();
    abortRef.current = ctrl;
    setSearching(true);
    fetch(`/api/search?q=${encodeURIComponent(query)}&type=all`, { signal: ctrl.signal })
      .then(r => r.json())
      .then(({ posts, accounts }) => {
        const result = { posts: posts ?? [], accounts: accounts ?? [] };
        searchCache.current.set(key, result);
        setSearchPosts(result.posts);
        setSearchAccounts(result.accounts);
        setSearching(false);
      })
      .catch(err => { if (err.name !== "AbortError") setSearching(false); });
  // dbPosts is read once per query on purpose: results must not reshuffle when the feed refreshes
  // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [query]);

  const hasResults = searchPosts.length > 0 || searchAccounts.length > 0;
  // Only block the screen with a spinner when there is nothing at all to show yet
  const showSpinner = searching && !hasResults;

  return (
    <div className="flex min-h-screen" style={{ background: "var(--bg)" }}>
      <Sidebar />

      <div className="flex-1 flex flex-col lg:ml-18 min-h-screen min-w-0">
        <MainHeader>
          <div className="flex justify-end">
            <button
              onClick={openSearch}
              aria-label="Search"
              className="flex items-center gap-2 h-9 px-3 rounded-[var(--radius-ui)] text-sm transition-colors hover:bg-[var(--bg-muted)]"
              style={{ background: "var(--bg-subtle)", border: "1px solid var(--border)", color: "var(--text-4)" }}
            >
              <Search size={16} strokeWidth={1.75} />
              <span className="hidden sm:inline">Search</span>
            </button>
          </div>
        </MainHeader>

        <main className="flex-1 px-4 md:px-8 pt-8 pb-24 lg:pb-8">
          <StoriesRow />

          <div className="flex items-end justify-between mb-4">
            <h2 className="text-[22px] font-medium" style={{ color: "var(--text-1)" }}>Feed</h2>
            <div className="flex items-center gap-4" role="tablist">
              {(["Latest", "Popular"] as const).map(tab => {
                const current = activeTab === tab;
                return (
                  <button
                    key={tab}
                    role="tab"
                    aria-selected={current}
                    onClick={() => setActiveTab(tab)}
                    className="relative h-8 text-sm font-medium transition-colors"
                    style={{ color: current ? "var(--text-1)" : "var(--text-5)" }}
                  >
                    {tab}
                    <span
                      className="absolute bottom-0 left-0 right-0 h-0.5 rounded-full transition-opacity"
                      style={{ background: "var(--text-1)", opacity: current ? 1 : 0 }}
                    />
                  </button>
                );
              })}
            </div>
          </div>

          {loading ? (
            <FeedGridSkeleton count={12} />
          ) : (
            <MasonryGrid
              posts={loading ? [] : shownPosts}
              category={null}
              loadFromDb={true}
            />
          )}
        </main>
      </div>

      <BottomNav />

      {/* ── Full-screen Search Overlay ── */}
      {searchOpen && (
        <div
          className="fixed inset-0 z-50 flex flex-col"
          style={{ background: "var(--bg)" }}
        >
          {/* Search header bar */}
          <div
            className="flex items-center gap-2 px-4 py-3 shrink-0"
            style={{ borderBottom: "1px solid var(--border)" }}
          >
            <button
              onClick={closeSearch}
              aria-label="Close search"
              className="flex items-center justify-center w-10 h-10 rounded-[var(--radius-ui)] transition-colors hover:bg-[var(--bg-hover)] shrink-0"
              style={{ color: "var(--text-2)" }}
            >
              <ArrowLeft size={18} strokeWidth={1.75} />
            </button>

            <div
              className="flex-1 flex items-center gap-2 h-10 px-3 rounded-[var(--radius-ui)]"
              style={{ background: "var(--bg-subtle)", border: "1px solid var(--border)" }}
            >
              <Search size={16} strokeWidth={1.75} className="shrink-0" style={{ color: "var(--text-5)" }} />
              <input
                ref={inputRef}
                value={search}
                onChange={e => setSearch(e.target.value)}
                placeholder="Search artists and work"
                maxLength={100}
                className="flex-1 bg-transparent text-sm outline-none"
                style={{ color: "var(--text-1)" }}
              />
              {search && (
                <button
                  onClick={() => { setSearch(""); setQuery(""); }}
                  aria-label="Clear search"
                  className="flex items-center justify-center w-6 h-6 rounded-md transition-colors hover:bg-[var(--bg-hover)] shrink-0"
                  style={{ color: "var(--text-5)" }}
                >
                  <X size={14} strokeWidth={1.75} />
                </button>
              )}
            </div>
          </div>

          {/* Result-type tabs — only when there's a query */}
          {query && hasResults && (
            <div
              className="flex gap-1 px-4 py-2 shrink-0 overflow-x-auto"
              role="tablist"
              style={{ borderBottom: "1px solid var(--border)", scrollbarWidth: "none" }}
            >
              {(["All", "Accounts", "Posts"] as ResultTab[]).map(tab => {
                const count =
                  tab === "All"      ? searchAccounts.length + searchPosts.length :
                  tab === "Accounts" ? searchAccounts.length :
                                       searchPosts.length;
                const active = resultTab === tab;
                return (
                  <button
                    key={tab}
                    role="tab"
                    aria-selected={active}
                    onClick={() => setResultTab(tab)}
                    className={`flex items-center gap-2 h-8 px-3 rounded-lg text-sm font-medium shrink-0 transition-colors ${active ? "" : "hover:bg-[var(--bg-hover)]"}`}
                    style={{
                      background: active ? "var(--bg-muted)" : undefined,
                      color: active ? "var(--text-1)" : "var(--text-4)",
                    }}
                  >
                    {tab}
                    {count > 0 && (
                      <span className="text-xs tabular-nums" style={{ color: "var(--text-5)" }}>
                        {count}
                      </span>
                    )}
                  </button>
                );
              })}
            </div>
          )}

          {/* Results body */}
          <div className="flex-1 overflow-y-auto" style={{ scrollbarWidth: "thin" }}>

            {/* Loading spinner */}
            {showSpinner && (
              <div className="flex items-center justify-center gap-3 py-20">
                <div className="w-4 h-4 rounded-full border-2 animate-spin"
                  style={{ borderColor: "var(--bg-muted)", borderTopColor: "var(--text-3)" }} />
                <span className="text-sm" style={{ color: "var(--text-5)" }}>Searching</span>
              </div>
            )}

            {/* No query yet — hint */}
            {!query && !searching && (
              <div className="flex flex-col items-center justify-center gap-2 py-24 px-6 text-center">
                <Search size={24} strokeWidth={1.75} style={{ color: "var(--text-5)" }} />
                <p className="text-sm font-medium mt-2" style={{ color: "var(--text-2)" }}>
                  Search Ortists
                </p>
                <p className="text-sm max-w-xs" style={{ color: "var(--text-5)" }}>
                  Find artists by name, tag or location, and work by title or category
                </p>
              </div>
            )}

            {/* Empty results */}
            {query && !searching && !hasResults && (
              <div className="flex flex-col items-center justify-center gap-2 py-24 px-6 text-center">
                <Search size={24} strokeWidth={1.75} style={{ color: "var(--text-5)" }} />
                <p className="text-sm font-medium mt-2" style={{ color: "var(--text-2)" }}>
                  No results for &ldquo;{query}&rdquo;
                </p>
                <p className="text-sm" style={{ color: "var(--text-5)" }}>
                  Try an artist&apos;s name, a medium like watercolor, or a city
                </p>
              </div>
            )}

            {/* ── Accounts tab ── */}
            {(resultTab === "All" || resultTab === "Accounts") && searchAccounts.length > 0 && (
              <section className="px-4 pt-6">
                {resultTab === "All" && (
                  <div className="flex items-center gap-2 mb-2">
                    <p className="text-sm font-medium" style={{ color: "var(--text-3)" }}>Accounts</p>
                    <span className="text-xs tabular-nums" style={{ color: "var(--text-6)" }}>
                      {searchAccounts.length}
                    </span>
                  </div>
                )}
                <div className="flex flex-col">
                  {searchAccounts.map(a => (
                    <Link
                      key={a.clerk_id}
                      href={`/u/${a.username ?? a.clerk_id}`}
                      onClick={closeSearch}
                      className="group flex items-center gap-3 py-3"
                      style={{ borderBottom: "1px solid var(--border)" }}
                    >
                      <Avatar name={a.display_name ?? a.username ?? "Artist"} src={a.avatar_url} size={44} />
                      <div className="flex-1 min-w-0">
                        <p className="text-sm font-medium truncate" style={{ color: "var(--text-1)" }}>
                          {a.display_name ?? a.username}
                        </p>
                        <div className="flex items-center gap-1 text-xs mt-0.5 min-w-0" style={{ color: "var(--text-5)" }}>
                          <span className="truncate">@{a.username}</span>
                          {a.location && (
                            <>
                              <span aria-hidden="true">·</span>
                              <MapPin size={12} strokeWidth={1.75} className="shrink-0" />
                              <span className="truncate">{a.location}</span>
                            </>
                          )}
                        </div>
                        <p className="text-xs mt-0.5 truncate" style={{ color: "var(--text-5)" }}>
                          {a.tag}
                          <span aria-hidden="true"> · </span>
                          <span className="tabular-nums">{a.followers_count.toLocaleString("en-IN")}</span> followers
                        </p>
                      </div>
                      <ChevronRight
                        size={16}
                        strokeWidth={1.75}
                        className="shrink-0 transition-colors"
                        style={{ color: "var(--text-6)" }}
                      />
                    </Link>
                  ))}
                </div>
              </section>
            )}

            {/* ── Posts tab ── */}
            {(resultTab === "All" || resultTab === "Posts") && searchPosts.length > 0 && (
              <section className="px-4 pt-6 pb-8">
                {resultTab === "All" && (
                  <div className="flex items-center gap-2 mb-2">
                    <p className="text-sm font-medium" style={{ color: "var(--text-3)" }}>Posts</p>
                    <span className="text-xs tabular-nums" style={{ color: "var(--text-6)" }}>
                      {searchPosts.length}
                    </span>
                  </div>
                )}
                <div className="columns-2 sm:columns-3 lg:columns-4 xl:columns-5 gap-4">
                  {searchPosts.map(p => (
                    <Link
                      key={p.id}
                      href={`/feed/${p.id}`}
                      onClick={closeSearch}
                      className="block break-inside-avoid mb-4 group"
                    >
                      <div className="relative overflow-hidden rounded-xl" style={{ background: "var(--bg-subtle)" }}>
                        <Image
                          src={firstImage(p.image_url)}
                          alt={p.title}
                          width={400}
                          height={500}
                          className="w-full object-cover transition-[filter] duration-200 group-hover:brightness-90"
                          sizes="(max-width: 768px) 50vw, 33vw"
                        />
                        {p.category && (
                          <span
                            className="absolute top-2 left-2 text-[11px] font-medium px-2 py-0.5 rounded-md"
                            style={{ background: "rgba(0,0,0,0.6)", color: "#fff" }}
                          >
                            {p.category}
                          </span>
                        )}
                      </div>
                      <div className="flex items-center gap-2 mt-2">
                        <Avatar name={p.author_name || p.author_username} src={p.author_avatar} size={20} />
                        <span className="text-xs truncate flex-1 min-w-0" style={{ color: "var(--text-3)" }}>
                          {p.author_name || p.author_username}
                        </span>
                        <span className="flex items-center gap-1 text-xs tabular-nums shrink-0" style={{ color: "var(--text-5)" }}>
                          <Heart size={12} strokeWidth={1.75} />
                          {p.likes_count}
                        </span>
                      </div>
                    </Link>
                  ))}
                </div>
              </section>
            )}
          </div>
        </div>
      )}
    </div>
  );
}
