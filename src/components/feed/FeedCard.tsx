"use client";

import { Post } from "@/lib/types";
import { type Post as DbPost } from "@/lib/db/posts";
import Avatar from "@/components/ui/Avatar";
import AuthPromptModal from "@/components/ui/AuthPromptModal";
import { HiringIcon } from "@/components/ui/NavIcons";
import { ChevronLeft, ChevronRight, MessageCircle, Play } from "lucide-react";
import ReactionButton from "@/components/ui/ReactionButton";
import Image from "next/image";
import { useRef, useState } from "react";
import { useUser } from "@clerk/nextjs";
import { useRouter } from "next/navigation";

interface FeedCardProps {
  post: Post;
  dbPost?: DbPost;
  priority?: boolean;
}

const isUUID = (s: string) => /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(s);
const isVideoUrl = (url: string) => /\.(mp4|webm|mov|avi|mkv|ogv)(\?|$)/i.test(url);

function parseGallery(raw: string): string[] | null {
  if (!raw.startsWith("[")) return null;
  try { const a = JSON.parse(raw); return Array.isArray(a) && a.length > 0 ? a : null; }
  catch { return null; }
}

/** Small dark chip that sits on top of artwork */
const overlayChip = "absolute flex items-center gap-1 h-6 px-2 rounded-md text-[11px] font-medium text-white";
const overlayBg   = { background: "rgba(0,0,0,0.6)" };

/** Round arrow that appears over a multi-image post on hover */
const arrowBtn = "absolute top-1/2 -translate-y-1/2 w-8 h-8 rounded-full flex items-center justify-center text-white opacity-0 group-hover:opacity-100 focus-visible:opacity-100 transition-opacity";

export default function FeedCard({ post, dbPost, priority = false }: FeedCardProps) {
  const { user } = useUser();
  const router = useRouter();
  const [promptOpen, setPromptOpen] = useState(false);
  const [carouselIdx, setCarouselIdx] = useState(0);
  const touchStartX = useRef<number | null>(null);

  const isOwn = !!user && !!post.userId && post.userId === user.id;

  function handleCardClick(e: React.MouseEvent) {
    if ((e.target as HTMLElement).closest("button")) return;
    // Guests can look at posts; login is asked only when they like, comment, etc.
    router.push(`/feed/${post.id}`);
  }

  return (
    <>
    <div
      className="block break-inside-avoid mb-6 group cursor-pointer"
      onClick={handleCardClick}
    >
      {/* Artwork */}
      <div className="relative overflow-hidden rounded-xl" style={{ background: "var(--bg-subtle)" }}>
        {(() => {
          const gallery = parseGallery(post.imageUrl);
          if (gallery) {
            const total = gallery.length;
            const idx = Math.min(carouselIdx, total - 1);
            const prev = (e: React.MouseEvent) => {
              e.stopPropagation();
              setCarouselIdx(i => Math.max(0, i - 1));
            };
            const next = (e: React.MouseEvent) => {
              e.stopPropagation();
              setCarouselIdx(i => Math.min(total - 1, i + 1));
            };
            return (
              <div
                className="relative"
                onTouchStart={e => { touchStartX.current = e.touches[0].clientX; }}
                onTouchEnd={e => {
                  if (touchStartX.current === null) return;
                  const diff = touchStartX.current - e.changedTouches[0].clientX;
                  if (diff > 40) setCarouselIdx(i => Math.min(total - 1, i + 1));
                  else if (diff < -40) setCarouselIdx(i => Math.max(0, i - 1));
                  touchStartX.current = null;
                }}
              >
                <Image
                  src={gallery[idx]}
                  alt={post.title}
                  width={post.imageWidth}
                  height={post.imageHeight}
                  priority={priority && idx === 0}
                  className="w-full object-cover transition-[filter] duration-200 group-hover:brightness-90"
                  sizes="(max-width: 768px) 50vw, 33vw"
                />

                {/* Counter */}
                {total > 1 && (
                  <span className={`${overlayChip} top-2 right-2 tabular-nums`} style={overlayBg}>
                    {idx + 1}/{total}
                  </span>
                )}

                {idx > 0 && (
                  <button onClick={prev} aria-label="Previous image" className={`${arrowBtn} left-2`} style={overlayBg}>
                    <ChevronLeft size={16} strokeWidth={2} />
                  </button>
                )}
                {idx < total - 1 && (
                  <button onClick={next} aria-label="Next image" className={`${arrowBtn} right-2`} style={overlayBg}>
                    <ChevronRight size={16} strokeWidth={2} />
                  </button>
                )}

                {/* Dot indicators */}
                {total > 1 && total <= 10 && (
                  <div className="absolute bottom-2 left-0 right-0 flex justify-center gap-1">
                    {gallery.map((_, i) => (
                      <button
                        key={i}
                        onClick={e => { e.stopPropagation(); setCarouselIdx(i); }}
                        aria-label={`Image ${i + 1}`}
                        className="w-1.5 h-1.5 rounded-full transition-colors"
                        style={{ background: i === idx ? "#fff" : "rgba(255,255,255,0.45)" }}
                      />
                    ))}
                  </div>
                )}
              </div>
            );
          }
          if (isVideoUrl(post.imageUrl)) {
            return (
              <div className="relative">
                <video
                  src={post.imageUrl}
                  className="w-full object-cover"
                  style={{ maxHeight: 400 }}
                  muted loop playsInline preload="metadata"
                  onMouseEnter={e => (e.currentTarget as HTMLVideoElement).play()}
                  onMouseLeave={e => { const v = e.currentTarget as HTMLVideoElement; v.pause(); v.currentTime = 0; }}
                />
                <span className={`${overlayChip} top-2 left-2`} style={overlayBg}>
                  <Play size={10} fill="currentColor" strokeWidth={0} />
                  Video
                </span>
              </div>
            );
          }
          return (
            <Image
              src={post.imageUrl}
              alt={post.title}
              width={post.imageWidth}
              height={post.imageHeight}
              priority={priority}
              className="w-full object-cover transition-[filter] duration-200 group-hover:brightness-90"
              sizes="(max-width: 768px) 50vw, 33vw"
            />
          );
        })()}
      </div>

      {/* Meta row */}
      <div className="flex items-center gap-2 mt-2">
        <Avatar name={post.username} src={post.avatar} size={24} />
        <span className="text-sm flex-1 truncate min-w-0" style={{ color: "var(--text-2)" }}>
          {post.username}
        </span>
        {/* Like toggle (stops the card from opening) */}
        <span onClick={e => e.stopPropagation()} className="shrink-0 tabular-nums">
          <ReactionButton
            postId={post.id}
            userId={user?.id}
            initialCount={post.likes}
            onNeedLogin={() => setPromptOpen(true)}
            size="sm"
            autoLoad={!!user && isUUID(post.id)}
          />
        </span>
        <div className="flex items-center gap-1 text-xs tabular-nums shrink-0" style={{ color: "var(--text-5)" }}>
          <MessageCircle size={13} strokeWidth={1.75} />
          <span>{post.comments}</span>
        </div>
        {/* Hire this artist straight from the feed (hidden on your own posts) */}
        {post.userId && !isOwn && (
          <button
            onClick={e => {
              e.preventDefault();
              e.stopPropagation();
              if (!user) { setPromptOpen(true); return; }
              router.push(`/hiring?hire=${encodeURIComponent(post.userId)}`);
            }}
            className="flex items-center gap-1 h-7 px-2 rounded-lg text-xs font-medium shrink-0 transition-[opacity,transform] hover:opacity-90 active:scale-[0.97]"
            style={{ background: "var(--buy-bg)", color: "var(--buy-text)" }}
            title={`Hire ${post.username}`}
          >
            <HiringIcon size={14} />
            Hire
          </button>
        )}
      </div>
    </div>

    {promptOpen && <AuthPromptModal onClose={() => setPromptOpen(false)} />}
    </>
  );
}
