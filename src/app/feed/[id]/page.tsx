"use client";

import BottomNav from "@/components/layout/BottomNav";
import MainHeader from "@/components/layout/MainHeader";
import Sidebar from "@/components/layout/Sidebar";
import PostDetailSkeleton from "@/components/ui/skeletons/PostDetailSkeleton";
import { type Comment } from "@/lib/db/comments";
import { type Post } from "@/lib/db/posts";
import { allPosts } from "@/lib/mockData";
import { useUser } from "@clerk/nextjs";
import { ArrowLeft, Bookmark, Check, Heart, Loader2, MessageCircle, Send, Share2, ShoppingBag, ShoppingCart, UserPlus } from "lucide-react";
import Link from "next/link";
import { useRouter } from "next/navigation";
import AuthPromptModal from "@/components/ui/AuthPromptModal";
import ReactionButton from "@/components/ui/ReactionButton";
import { use, useEffect, useRef, useState } from "react";

import MasonryGrid from "@/components/feed/MasonryGrid";
import ArtworkViewer from "@/components/ui/ArtworkViewer";
import WallPreview from "@/components/ui/WallPreview";
import { buyerPriceLabel } from "@/lib/pricing";
import { firstImage } from "@/lib/imageUrl";
import { followStyle } from "@/lib/followStyle";

/** "just now", "5 min ago", "3 days ago", then the date. */
function timeAgo(ts: string): string {
  const mins = Math.floor((Date.now() - new Date(ts).getTime()) / 60000);
  if (mins < 1) return "just now";
  if (mins < 60) return `${mins} min ago`;
  const hrs = Math.floor(mins / 60);
  if (hrs < 24) return `${hrs} hour${hrs === 1 ? "" : "s"} ago`;
  const days = Math.floor(hrs / 24);
  if (days < 30) return `${days} day${days === 1 ? "" : "s"} ago`;
  return new Date(ts).toLocaleDateString("en-IN", { day: "numeric", month: "short", year: "numeric" });
}

const UUID_RE =/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

export default function FeedPostPage({ params }: { params: Promise<{ id: string }> }) {
  const { id } = use(params);
  const { user } = useUser();
  const router = useRouter();
  const isUUID = UUID_RE.test(id);

  const [post, setPost]               = useState<Post | null>(null);
  const [author, setAuthor]           = useState<{ name: string; username: string; avatar: string; clerkId: string } | null>(null);
  const [liked, setLiked]             = useState(false);
  const [saved, setSaved]             = useState(false);
  const [following, setFollowing]     = useState(false);
  const [likeCount, setLikeCount]     = useState(0);
  const [comments, setComments]       = useState<Comment[]>([]);
  const [commentText, setCommentText] = useState("");
  const [loading, setLoading]         = useState(true);
  const [viewerOpen, setViewerOpen]   = useState(false);
  const [inCart, setInCart]           = useState(false);
  const [cartBusy, setCartBusy]       = useState(false);
  const [cartError, setCartError]     = useState<string | null>(null);
  const [relatedPosts, setRelatedPosts] = useState<Post[]>([]);
  const [shared, setShared]           = useState(false);
  const [likePending, setLikePending] = useState(false);
  const [savePending, setSavePending] = useState(false);
  const [authPrompt, setAuthPrompt]   = useState(false); // guest tried to like/comment/etc.
  const commentInputRef               = useRef<HTMLInputElement>(null);

  const mockPost = allPosts.find(p => p.id === id) ?? allPosts[0];
  const related  = allPosts.filter(p => p.id !== mockPost.id && p.category === mockPost.category).slice(0, 8);

  // Effect 1: fetch post + comments as soon as the id is known — no auth wait
  useEffect(() => {
    if (!isUUID) { setLikeCount(mockPost.likes); setLoading(false); return; }

    Promise.all([
      fetch(`/api/posts/${id}`).then(r => r.json()),
      fetch(`/api/comments?postId=${id}`).then(r => r.json()),
    ]).then(([postData, commentData]) => {
      if (postData.post) {
        const p: Post = postData.post;
        setPost(p);
        setLikeCount(p.likes_count);

        // Author profile (sequential — needs p.user_id)
        fetch(`/api/profiles?username=${p.user_id}`)
          .then(r => r.json())
          .then(({ profile }) => {
            if (profile) setAuthor({
              name:     profile.display_name ?? profile.username ?? p.author_name,
              username: profile.username ?? p.author_username,
              avatar:   profile.avatar_url ?? p.author_avatar ?? "",
              clerkId:  profile.clerk_id,
            });
          });

        // Related posts, loaded once (no endless loading on this page — it kept
        // firing when the phone keyboard opened and showed a loader under the image).
        // Same category first, topped up with the latest posts if there are few.
        const sameCat = p.category
          ? fetch(`/api/posts?category=${encodeURIComponent(p.category)}&limit=24`).then(r => r.json()).then(d => (d.posts ?? []) as Post[])
          : Promise.resolve([] as Post[]);
        sameCat.then(async list => {
          let more = list.filter(rp => rp.id !== id);
          if (more.length < 8) {
            const latest: Post[] = await fetch(`/api/posts?limit=24`).then(r => r.json()).then(d => d.posts ?? []);
            const seen = new Set(more.map(rp => rp.id));
            more = [...more, ...latest.filter(rp => rp.id !== id && !seen.has(rp.id))];
          }
          setRelatedPosts(more.slice(0, 24));
        }).catch(() => {});
      }
      setComments(commentData.comments ?? []);
      setLoading(false);
    });
  // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [id]);

  // Effect 2: once Clerk resolves, fetch liked/saved/following state (non-blocking)
  useEffect(() => {
    if (!user || !isUUID) return;
    fetch(`/api/posts/${id}?userId=${user.id}`)
      .then(r => r.json())
      .then(({ liked: l, saved: s }) => { setLiked(!!l); setSaved(!!s); })
      .catch(() => {});
  }, [id, user?.id]); // eslint-disable-line

  // Effect 3: following status (needs both user + post.user_id)
  useEffect(() => {
    if (!user || !post?.user_id || !isUUID) return;
    fetch(`/api/follows?followerId=${user.id}&followingId=${post.user_id}`)
      .then(r => r.json())
      .then(({ following: f }) => setFollowing(f));
  }, [user, post?.user_id, isUUID]);

  // Native share sheet on phones (WhatsApp, Instagram…); copy link elsewhere
  async function handleShare() {
    const url = window.location.href;
    const title = post?.title || "Artwork on Ortists";
    try {
      if (navigator.share) {
        await navigator.share({ title, text: author ? `${title} by ${author.name}` : title, url });
      } else {
        await navigator.clipboard.writeText(url);
        setShared(true);
        setTimeout(() => setShared(false), 2000);
      }
    } catch {
      // user closed the share sheet — nothing to do
    }
  }

  async function handleLike() {
    if (!isUUID) { setLiked(l => !l); setLikeCount(c => liked ? Math.max(0, c - 1) : c + 1); return; }
    if (!user) { setAuthPrompt(true); return; }
    if (likePending) return; // ignore double taps while the last one is saving
    const wasLiked = liked;
    setLikePending(true);
    setLiked(!wasLiked);
    setLikeCount(c => wasLiked ? Math.max(0, c - 1) : c + 1);
    try {
      const res = await fetch(`/api/posts/${id}`, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ action: wasLiked ? "unlike" : "like", userId: user.id }),
      });
      const data = await res.json().catch(() => ({}));
      if (!res.ok) throw new Error(data.error);
      if (typeof data.likes_count === "number") setLikeCount(data.likes_count);
    } catch {
      // Didn't save — put the heart back how it was
      setLiked(wasLiked);
      setLikeCount(c => wasLiked ? c + 1 : Math.max(0, c - 1));
    } finally {
      setLikePending(false);
    }
  }

  async function handleSave() {
    if (!isUUID) { setSaved(s => !s); return; }
    if (!user) { setAuthPrompt(true); return; }
    if (savePending) return; // ignore double taps while the last one is saving
    const wasSaved = saved;
    setSavePending(true);
    setSaved(!wasSaved);
    try {
      const res = await fetch(`/api/posts/${id}`, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ action: wasSaved ? "unsave" : "save", userId: user.id }),
      });
      if (!res.ok) throw new Error("save failed");
    } catch {
      // Didn't save — don't keep showing "Saved"
      setSaved(wasSaved);
    } finally {
      setSavePending(false);
    }
  }

  async function handleFollow() {
    if (!user) { setAuthPrompt(true); return; }
    if (!post?.user_id) return;
    const wasFollowing = following;
    setFollowing(!wasFollowing);
    const res = await fetch("/api/follows", {
      method: wasFollowing ? "DELETE" : "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ followerId: user.id, followingId: post.user_id }),
    });
    if (!res.ok) setFollowing(wasFollowing); // revert on failure
  }

  // Buying: both buttons lead to /checkout (address → delivery check → summary → payment)
  function handleBuyNow() {
    if (!user) { setAuthPrompt(true); return; }
    router.push(`/checkout?buy=${id}`);
  }

  async function handleAddToCart() {
    if (!user) { setAuthPrompt(true); return; }
    if (inCart) { router.push("/cart"); return; }
    if (cartBusy) return;
    setCartBusy(true); setCartError(null);
    try {
      const res = await fetch("/api/cart", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ postId: id }),
      });
      const data = await res.json().catch(() => ({}));
      if (!res.ok) throw new Error(data.error ?? "Could not add this to your cart.");
      setInCart(true);
      window.dispatchEvent(new Event("ortists:cart-changed"));
    } catch (e) {
      setCartError(e instanceof Error ? e.message : "Could not add this to your cart.");
    } finally {
      setCartBusy(false);
    }
  }

  async function submitComment() {
    if (!commentText.trim()) return;
    if (isUUID && !user) { setAuthPrompt(true); return; }
    if (!isUUID || !user) {
      setComments(prev => [{
        id: String(Date.now()), user_id: user?.id ?? "anon",
        author_name: user?.fullName ?? "You", author_avatar: user?.imageUrl ?? null,
        post_id: id, text: commentText.trim(), created_at: new Date().toISOString(),
      }, ...prev]);
      setCommentText("");
      return;
    }
    const res = await fetch("/api/comments", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        user_id: user.id,
        author_name: user.fullName ?? user.username ?? "You",
        author_avatar: user.imageUrl,
        post_id: id,
        text: commentText.trim(),
      }),
    });
    const { comment } = await res.json();
    if (comment) { setComments(prev => [comment, ...prev]); setCommentText(""); }
  }

  const img      = firstImage(post?.image_url ?? mockPost.imageUrl);
  const isVideo  = /\.(mp4|webm|mov|avi|mkv|ogv)(\?|$)/i.test(img);
  const title    = post?.title    ?? mockPost.title;
  const cat      = (post?.category ?? mockPost.category)?.replace(/^gallery:/, "");
  const typeLabel = post?.medium ?? "Digital";

  // Parse structured description (gallery posts embed price as JSON)
  let descText: string | null = null;
  let descPrice: string | null = null;
  let descDimensions: string | null = null;
  if (post?.description) {
    try {
      const parsed = JSON.parse(post.description);
      if (parsed._price !== undefined) { descPrice = parsed._price ?? null; descText = parsed._desc ?? null; descDimensions = parsed._dimensions ?? null; }
      else { descText = post.description; }
    } catch { descText = post.description; }
  }
  const uname  = author?.username  ?? post?.author_username ?? mockPost.username;
  const udisp  = author?.name      ?? post?.author_name     ?? mockPost.username;
  const avatar = author?.avatar    ?? post?.author_avatar   ?? mockPost.avatar;
  const profileHref = post?.user_id ? `/u/${post.user_id}` : `/u/${uname}`;

  return (
    <div className="flex min-h-screen" style={{ background: "var(--bg)" }}>
      <Sidebar />
      <div className="flex-1 flex flex-col lg:ml-17 min-h-screen min-w-0">
        {/* Back sits in the top bar, on the same line as the cart and bell */}
        <MainHeader>
          <button
            onClick={() => router.back()}
            className="inline-flex items-center gap-2 text-sm font-medium h-9 pl-2.5 pr-3.5 rounded-xl transition-opacity hover:opacity-70"
            style={{ color: "var(--text-2)", background: "var(--bg-subtle)" }}
          >
            <ArrowLeft size={16} /> Back
          </button>
        </MainHeader>
        <main className="flex-1 pb-24 lg:pb-12">

          {loading && isUUID && <PostDetailSkeleton />}

          <div className={loading && isUUID ? "hidden" : undefined}>

            {/* The work at its own size (the box is the image), its label beside
                it, and more work filling the rest of the row on wide screens. */}
            <div className="px-4 md:px-8 pt-4 lg:pt-8">
              <div className="flex flex-col lg:flex-row lg:items-start gap-8 xl:gap-10">

                {/* ── The work ── */}
                <section className="min-w-0 lg:w-fit lg:max-w-[52%] xl:max-w-[46%] lg:shrink-0">
                  <div className="lg:sticky lg:top-20">
                    <div>
                      {isVideo ? (
                        <video src={img} controls className="block max-w-full" style={{ background: "#000", maxHeight: "calc(100svh - 160px)", borderRadius: "var(--radius-art)" }} />
                      ) : (
                        <button
                          type="button"
                          className="cursor-zoom-in block max-w-full"
                          onClick={() => setViewerOpen(true)}
                          onContextMenu={e => e.preventDefault()}
                          aria-label="View full size"
                        >
                          {/* eslint-disable-next-line @next/next/no-img-element */}
                          <img
                            src={img} alt={title}
                            className="block max-w-full h-auto w-auto"
                            style={{ maxHeight: "calc(100svh - 160px)", borderRadius: "var(--radius-art)" }}
                            draggable={false}
                          />
                        </button>
                      )}
                    </div>

                    {/* Actions belong to the work, so they sit under it */}
                    <div className="flex items-center gap-2 mt-3">
                      {isUUID ? (
                        <ReactionButton
                          postId={id}
                          userId={user?.id}
                          initialCount={likeCount}
                          onNeedLogin={() => setAuthPrompt(true)}
                        />
                      ) : (
                        <button
                          onClick={handleLike}
                          className="flex items-center gap-1.5 text-sm font-medium h-9 px-3 rounded-[var(--radius-ui)] transition hover:opacity-80"
                          style={{ background: "var(--bg-subtle)", color: liked ? "var(--text-1)" : "var(--text-3)" }}
                        >
                          <Heart size={15} fill={liked ? "currentColor" : "none"} />
                          {likeCount}
                        </button>
                      )}
                      <button
                        onClick={() => {
                          commentInputRef.current?.scrollIntoView({ behavior: "smooth", block: "center" });
                          commentInputRef.current?.focus({ preventScroll: true });
                        }}
                        className="flex items-center gap-1.5 text-sm h-9 px-3 rounded-[var(--radius-ui)] transition hover:opacity-80"
                        style={{ background: "var(--bg-subtle)", color: "var(--text-3)" }}>
                        <MessageCircle size={15} /> {comments.length || "Comment"}
                      </button>
                      <button
                        onClick={handleShare}
                        className="flex items-center gap-1.5 text-sm h-9 px-3 rounded-[var(--radius-ui)] transition hover:opacity-80"
                        style={{ background: "var(--bg-subtle)", color: shared ? "var(--positive)" : "var(--text-3)" }}>
                        {shared ? <Check size={15} /> : <Share2 size={15} />} {shared ? "Link copied" : "Share"}
                      </button>
                      <div className="flex-1" />
                      <button
                        onClick={handleSave}
                        aria-pressed={saved}
                        className="flex items-center gap-1.5 text-sm font-medium h-9 px-3.5 rounded-[var(--radius-ui)] transition hover:opacity-80"
                        style={{ border: "1px solid var(--border-card)", color: "var(--text-1)" }}
                      >
                        <Bookmark size={15} fill={saved ? "currentColor" : "none"} />
                        {saved ? "Saved" : "Save"}
                      </button>
                    </div>
                  </div>
                </section>

                {/* ── The label ── */}
                <aside className="lg:flex-1 lg:max-w-[560px] xl:flex-none xl:w-[340px] 2xl:w-[380px] xl:shrink-0 flex flex-col gap-8 min-w-0">

                  <header>
                    <p className="t-label" style={{ color: "var(--text-4)" }}>
                      {[cat || "Art", typeLabel].filter(Boolean).join("  ·  ")}
                    </p>
                    <h1 className="mt-3 break-words" style={{ color: "var(--text-1)", fontSize: "clamp(30px, 3vw, 44px)", lineHeight: 1.05, letterSpacing: "-0.025em", fontWeight: 400 }}>
                      {title}
                    </h1>

                    {/* Artist */}
                    <div className="flex items-center gap-3 mt-5">
                      <Link href={profileHref} className="shrink-0">
                        {/* eslint-disable-next-line @next/next/no-img-element */}
                        <img src={avatar} alt="" className="w-10 h-10 rounded-full object-cover block" style={{ background: "var(--bg-muted)" }} />
                      </Link>
                      <div className="flex-1 min-w-0">
                        <Link href={profileHref} className="block text-[15px] font-medium truncate hover:underline" style={{ color: "var(--text-1)" }}>{udisp}</Link>
                        <p className="text-[13px] truncate" style={{ color: "var(--text-5)" }}>@{uname}</p>
                      </div>
                      {user?.id !== post?.user_id && (
                        <button
                          onClick={handleFollow}
                          className="text-sm font-medium h-9 px-4 rounded-[var(--radius-ui)] shrink-0 transition hover:opacity-85"
                          style={followStyle(following)}
                        >
                          {following ? "Following" : "Follow"}
                        </button>
                      )}
                    </div>
                  </header>

                  {/* Price and buying: the one place the accent appears */}
                  {descPrice && (
                    <section className="flex flex-col gap-4 py-6" style={{ borderTop: "1px solid var(--border)", borderBottom: "1px solid var(--border)" }}>
                      <div className="flex items-end justify-between gap-3">
                        <p className="tabular-nums" style={{ color: "var(--text-1)", fontSize: 32, lineHeight: 1, letterSpacing: "-0.02em" }}>
                          {buyerPriceLabel(descPrice) ?? descPrice}
                        </p>
                        <p className="text-[13px] text-right" style={{ color: "var(--text-5)" }}>
                          Original artwork<br />Delivery added at checkout
                        </p>
                      </div>
                      {post?.user_id === user?.id ? (
                        <p className="text-[13px] px-3 py-2.5 rounded-[var(--radius-ui)]" style={{ background: "var(--bg-subtle)", color: "var(--text-4)" }}>
                          This is your own listing. Buyers see Buy now and Add to cart here.
                        </p>
                      ) : !/^\s*(₹|rs\.?|inr)?\s*\d/i.test(descPrice) ? (
                        <p className="text-[13px] px-3 py-2.5 rounded-[var(--radius-ui)]" style={{ background: "var(--bg-subtle)", color: "var(--text-4)" }}>
                          Online payment is available only for artworks priced in ₹.
                        </p>
                      ) : (
                        <>
                          <div className="flex flex-col sm:flex-row gap-2">
                            <button
                              onClick={handleBuyNow}
                              className="w-full sm:w-auto sm:flex-1 h-12 shrink-0 rounded-[var(--radius-ui)] font-medium text-[15px] transition-opacity hover:opacity-90 flex items-center justify-center gap-2"
                              style={{ background: "var(--accent)", color: "var(--accent-ink)" }}
                            >
                              <ShoppingBag size={16} />
                              Buy now
                            </button>
                            <button
                              onClick={handleAddToCart}
                              disabled={cartBusy}
                              className="w-full sm:w-auto sm:flex-1 h-12 shrink-0 rounded-[var(--radius-ui)] font-medium text-[15px] transition-opacity hover:opacity-85 disabled:opacity-60 flex items-center justify-center gap-2"
                              style={{ color: "var(--text-1)", border: "1px solid var(--border-card)" }}
                            >
                              {cartBusy ? <Loader2 size={15} className="animate-spin" /> : inCart ? <Check size={15} /> : <ShoppingCart size={15} />}
                              {inCart ? "Go to cart" : "Add to cart"}
                            </button>
                          </div>
                          {cartError && (
                            <p role="alert" className="text-[13px] px-3 py-2 rounded-[var(--radius-ui)]"
                              style={{ background: "rgba(239,68,68,0.1)", color: "var(--danger)" }}>
                              {cartError}
                            </p>
                          )}
                        </>
                      )}
                      {/* See it on a wall, drawn to scale from the listed size */}
                      {!isVideo && <WallPreview imageUrl={img} dimensions={descDimensions} />}
                    </section>
                  )}

                  {descText && (
                    <p className="text-[15px] leading-relaxed whitespace-pre-wrap break-words" style={{ color: "var(--text-2)" }}>{descText}</p>
                  )}

                  {/* Details: only what the artist actually entered */}
                  {(() => {
                    const rows = [
                      { label: "Medium", value: post?.medium ?? null },
                      { label: "Style",  value: post?.style ?? null },
                      { label: "Size",   value: descDimensions },
                      { label: "Posted", value: post?.created_at ? new Date(post.created_at).toLocaleDateString("en-IN", { day: "numeric", month: "long", year: "numeric" }) : null },
                    ].filter(r => !!r.value);
                    const tags = (post?.tags ?? []).filter(t => t && t !== cat);
                    if (!rows.length && !tags.length) return null;
                    return (
                      <section>
                        <dl>
                          {rows.map(r => (
                            <div key={r.label} className="flex items-baseline justify-between gap-4 py-2.5" style={{ borderBottom: "1px solid var(--border)" }}>
                              <dt className="text-[13px] shrink-0" style={{ color: "var(--text-5)" }}>{r.label}</dt>
                              <dd className="text-[14px] text-right capitalize break-words min-w-0" style={{ color: "var(--text-2)" }}>{r.value}</dd>
                            </div>
                          ))}
                        </dl>
                        {tags.length > 0 && (
                          <div className="flex flex-wrap gap-1.5 mt-4">
                            {tags.map(t => (
                              <span key={t} className="px-2.5 py-1 rounded-md text-[12px]"
                                style={{ background: "var(--bg-subtle)", color: "var(--text-4)" }}>
                                {t}
                              </span>
                            ))}
                          </div>
                        )}
                      </section>
                    );
                  })()}

                  {/* Comments */}
                  <section className="flex flex-col gap-4">
                    <h2 className="flex items-baseline gap-2 text-[15px] font-medium" style={{ color: "var(--text-1)" }}>
                      Comments
                      {comments.length > 0 && <span className="text-[13px]" style={{ color: "var(--text-5)" }}>{comments.length}</span>}
                    </h2>

                    <form onSubmit={e => { e.preventDefault(); submitComment(); }} className="flex items-center gap-2.5">
                      {user && (
                        // eslint-disable-next-line @next/next/no-img-element
                        <img src={user.imageUrl} alt="" className="w-8 h-8 rounded-full object-cover shrink-0" />
                      )}
                      <label htmlFor="post-comment" className="sr-only">Write a comment</label>
                      <input
                        id="post-comment"
                        ref={commentInputRef}
                        value={commentText}
                        onChange={e => setCommentText(e.target.value)}
                        placeholder={comments.length ? "Add a comment" : "Be the first to comment"}
                        autoComplete="off"
                        className="flex-1 min-w-0 h-10 px-3.5 rounded-[var(--radius-ui)] text-base md:text-sm outline-none"
                        style={{ background: "var(--bg-input)", border: "1px solid var(--border-card)", color: "var(--text-1)" }}
                      />
                      <button type="submit" disabled={!commentText.trim()} aria-label="Post comment"
                        className="w-10 h-10 rounded-[var(--radius-ui)] flex items-center justify-center shrink-0 transition-opacity hover:opacity-85 disabled:opacity-35"
                        style={{ background: "var(--buy-bg)", color: "var(--buy-text)" }}>
                        <Send size={15} />
                      </button>
                    </form>

                    {comments.length > 0 && (
                      <ul className="flex flex-col gap-5">
                        {comments.map(c => (
                          <li key={c.id} className="flex gap-3">
                            {c.author_avatar ? (
                              // eslint-disable-next-line @next/next/no-img-element
                              <img src={c.author_avatar} alt="" className="w-8 h-8 rounded-full object-cover shrink-0" />
                            ) : (
                              <span aria-hidden className="w-8 h-8 rounded-full shrink-0 flex items-center justify-center text-[13px] font-medium"
                                style={{ background: "var(--bg-muted)", color: "var(--text-1)" }}>
                                {(c.author_name?.trim()[0] ?? "?").toUpperCase()}
                              </span>
                            )}
                            <div className="min-w-0 flex-1">
                              <p className="flex items-baseline gap-2">
                                <span className="text-[13px] font-medium truncate" style={{ color: "var(--text-1)" }}>{c.author_name}</span>
                                <span className="text-[12px] shrink-0" style={{ color: "var(--text-5)" }}>{timeAgo(c.created_at)}</span>
                              </p>
                              <p className="text-[14px] leading-relaxed break-words mt-0.5" style={{ color: "var(--text-2)" }}>{c.text}</p>
                            </div>
                          </li>
                        ))}
                      </ul>
                    )}
                  </section>
                </aside>

                {/* ── More work, beside the label on wide screens ── */}
                <section className="hidden xl:block flex-1 min-w-0" aria-label="More work">
                  <div className="flex items-baseline justify-between mb-4">
                    <h2 className="t-label">More {cat ? <>in <span className="capitalize">{cat}</span></> : "like this"}</h2>
                    <Link href="/feed" className="text-sm underline underline-offset-4 transition-opacity hover:opacity-70" style={{ color: "var(--text-3)", textDecorationColor: "var(--border-card)" }}>Browse all</Link>
                  </div>
                  <MasonryGrid posts={relatedPosts} loadFromDb={false} category={cat ?? undefined} columns="columns-2 2xl:columns-3" />
                </section>
              </div>

              {/* ── More work below, on screens too narrow to sit it beside ── */}
              <section className="xl:hidden mt-16 lg:mt-24 pt-10" style={{ borderTop: "1px solid var(--border)" }}>
                <div className="flex items-baseline justify-between mb-6">
                  <h2 style={{ color: "var(--text-1)", fontSize: "clamp(22px, 2vw, 28px)", letterSpacing: "-0.02em", fontWeight: 450 }}>
                    More {cat ? <>in <span className="capitalize">{cat}</span></> : "like this"}
                  </h2>
                  <Link href="/feed" className="text-sm underline underline-offset-4 transition-opacity hover:opacity-70" style={{ color: "var(--text-3)", textDecorationColor: "var(--border-card)" }}>Browse all</Link>
                </div>
                <MasonryGrid posts={relatedPosts} loadFromDb={false} category={cat ?? undefined} columns="columns-2 sm:columns-3 lg:columns-4" />
              </section>
            </div>
          </div>
        </main>
      </div>
      <BottomNav />

      {viewerOpen && (
        <ArtworkViewer src={img} alt={title} onClose={() => setViewerOpen(false)} />
      )}
      {authPrompt && <AuthPromptModal onClose={() => setAuthPrompt(false)} />}

    </div>
  );
}
