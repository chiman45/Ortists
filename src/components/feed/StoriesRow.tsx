"use client";

import { useUser } from "@clerk/nextjs";
import { CreateIcon } from "@/components/ui/NavIcons";
import { Loader2, Play, X } from "lucide-react";
import { useEffect, useState } from "react";
import type { StoryItem } from "./StoryViewer";
import StoryViewer from "./StoryViewer";
import StoryCreativeEditor from "./StoryCreativeEditor";

interface DbStory {
  id: string;
  user_id: string;
  author_name: string;
  author_username: string;
  author_avatar: string | null;
  image_url: string;
  created_at: string;
  expires_at: string;
}

type RichStory = StoryItem & { storyIds: string[] };

function timeAgo(iso: string) {
  const m = Math.floor((Date.now() - new Date(iso).getTime()) / 60000);
  if (m < 1)  return "just now";
  if (m < 60) return `${m}m ago`;
  const h = Math.floor(m / 60);
  if (h < 24) return `${h}h ago`;
  return `${Math.floor(h / 24)}d ago`;
}

function groupStories(raw: DbStory[]): RichStory[] {
  // API returns stories newest-first; group by author first, then play each
  // author's stories oldest → newest so a freshly-added story appears after
  // (not before) the ones already posted.
  const map = new Map<string, DbStory[]>();
  raw.forEach(s => {
    if (!map.has(s.user_id)) map.set(s.user_id, []);
    map.get(s.user_id)!.push(s);
  });
  return Array.from(map.values()).map(userStoriesNewestFirst => {
    const newest = userStoriesNewestFirst[0];
    const userStories = [...userStoriesNewestFirst].reverse(); // oldest → newest
    return {
      id:          newest.user_id,
      username:    newest.author_username,
      displayName: newest.author_name,
      avatar:      newest.author_avatar ?? `https://i.pravatar.cc/80?u=${newest.user_id}`,
      role:        "Artist",
      time:        timeAgo(newest.created_at),
      frames:      userStories.map(s => ({ image: s.image_url, duration: 5000 })),
      storyIds:    userStories.map(s => s.id),
    } satisfies RichStory;
  });
}

async function loadStories(): Promise<RichStory[]> {
  const res = await fetch("/api/stories");
  const { stories } = await res.json();
  return groupStories(stories ?? []);
}

// localStorage key: map of { [storyUserId]: newestStoryId }
// When new story is posted, newestStoryId changes → treated as unviewed again
const LS_KEY = "ortist_viewed_stories";

function loadViewed(): Record<string, string> {
  try { return JSON.parse(localStorage.getItem(LS_KEY) ?? "{}"); }
  catch { return {}; }
}

function saveViewed(viewed: Record<string, string>) {
  localStorage.setItem(LS_KEY, JSON.stringify(viewed));
}

export default function StoriesRow() {
  const { user } = useUser();

  const [stories, setStories]       = useState<RichStory[]>([]);
  const [viewingIdx, setViewingIdx] = useState<number | null>(null);
  const [creating, setCreating]     = useState(false);
  const [uploading, setUploading]   = useState(false);
  const [error, setError]           = useState<string | null>(null);
  // Map of storyUserId → newestStoryId that was viewed
  const [viewed, setViewed]         = useState<Record<string, string>>({});

  useEffect(() => {
    setViewed(loadViewed());
    loadStories().then(setStories);
  }, []);

  function markViewed(story: RichStory) {
    // storyIds is ordered oldest → newest, so the last entry is the newest
    const newestId = story.storyIds[story.storyIds.length - 1];
    if (!newestId) return;
    setViewed(prev => {
      const next = { ...prev, [story.id]: newestId };
      saveViewed(next);
      return next;
    });
  }

  function isViewed(story: RichStory): boolean {
    const newestId = story.storyIds[story.storyIds.length - 1];
    return !!newestId && viewed[story.id] === newestId;
  }

  function openStory(idx: number) {
    setViewingIdx(idx);
    markViewed(stories[idx]);
  }

  async function publishStory(file: File | Blob) {
    if (!user) return;
    setUploading(true);
    setError(null);
    try {
      const form = new FormData();
      form.append("file", file, "story.jpg");
      const uploadRes = await fetch("/api/upload", { method: "POST", body: form });
      const { url, error: uploadErr } = await uploadRes.json();
      if (uploadErr || !url) throw new Error(uploadErr ?? "Upload failed");

      const storyRes = await fetch("/api/stories", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          user_id:         user.id,
          author_name:     user.fullName ?? user.username ?? "Artist",
          author_username: user.username ?? user.id.slice(0, 12),
          author_avatar:   user.imageUrl,
          image_url:       url,
        }),
      });
      const { error: storyErr } = await storyRes.json();
      if (storyErr) throw new Error(storyErr);

      setStories(await loadStories());
      setCreating(false);
    } catch (err) {
      setError(err instanceof Error ? err.message : "Something went wrong");
      throw err;
    } finally {
      setUploading(false);
    }
  }

  async function deleteMyStory(storyIds: string[]) {
    await Promise.all(storyIds.map(id => fetch(`/api/stories/${id}`, { method: "DELETE" })));
    setStories(await loadStories());
  }

  const myStoryIdx = stories.findIndex(s => s.id === user?.id);
  const others     = stories.filter(s => s.id !== user?.id);

  return (
    <>
      <section className="mb-12">
        <div className="flex items-end justify-between mb-4">
          <h2 className="text-[22px] font-medium" style={{ color: "var(--text-1)" }}>Stories</h2>
          {stories.length > 0 && (
            <button
              onClick={() => openStory(0)}
              className="flex items-center gap-2 h-8 px-2 -mr-2 rounded-lg text-sm transition-colors hover:bg-[var(--bg-hover)]"
              style={{ color: "var(--text-4)" }}
            >
              <Play size={12} fill="currentColor" strokeWidth={0} />
              Watch all
            </button>
          )}
        </div>

        <div className="flex gap-4 overflow-x-auto pb-1" style={{ scrollbarWidth: "none" }}>
          {/* Add story */}
          <div className="flex flex-col items-center gap-2 shrink-0" style={{ width: RING }}>
            <button
              onClick={() => setCreating(true)}
              disabled={uploading}
              aria-label="Add a story"
              className="flex items-center justify-center rounded-full transition-colors hover:bg-[var(--bg-hover)]"
              style={{ width: RING, height: RING, border: "1.5px dashed var(--text-6)", color: "var(--text-3)" }}
            >
              {uploading
                ? <Loader2 size={20} strokeWidth={1.75} className="animate-spin" />
                : <CreateIcon size={22} />
              }
            </button>
            <span className="text-[11px]" style={{ color: "var(--text-4)" }}>
              {uploading ? "Adding" : "Add"}
            </span>
          </div>

          {/* My story */}
          {myStoryIdx !== -1 && (
            <StoryBubble
              story={stories[myStoryIdx]}
              viewed={isViewed(stories[myStoryIdx])}
              onClick={() => openStory(myStoryIdx)}
              canDelete
              onDelete={() => deleteMyStory(stories[myStoryIdx].storyIds)}
            />
          )}

          {/* Others */}
          {others.map(story => (
            <StoryBubble
              key={story.id}
              story={story}
              viewed={isViewed(story)}
              onClick={() => openStory(stories.indexOf(story))}
            />
          ))}

          {stories.length === 0 && !uploading && (
            <p className="text-sm self-center pb-6" style={{ color: "var(--text-5)" }}>
              No stories in the last 24 hours
            </p>
          )}
        </div>

        {error && <p className="text-xs mt-2" style={{ color: "#E5484D" }}>{error}</p>}
      </section>

      {viewingIdx !== null && (
        <StoryViewer
          stories={stories}
          startIndex={viewingIdx}
          onClose={() => setViewingIdx(null)}
          currentUserId={user?.id}
          onDeleteFrame={async (storyId) => {
            await fetch(`/api/stories/${storyId}`, { method: "DELETE" });
            setStories(await loadStories());
          }}
          onViewFrame={(storyId) => {
            if (!user) return;
            fetch(`/api/stories/${storyId}`, {
              method: "POST",
              headers: { "Content-Type": "application/json" },
              body: JSON.stringify({ viewerId: user.id }),
            }).catch(() => {});
          }}
        />
      )}

      {creating && (
        <StoryCreativeEditor
          onClose={() => setCreating(false)}
          onPublish={publishStory}
        />
      )}
    </>
  );
}

/** Story size: the painted ring from the Ortists logo marks a story you haven't seen yet */
const RING = 64;
const AVATAR = 42;

function StoryBubble({
  story, viewed, onClick, canDelete, onDelete,
}: {
  story: RichStory;
  viewed: boolean;
  onClick: () => void;
  canDelete?: boolean;
  onDelete?: () => void;
}) {
  return (
    <div className="flex flex-col items-center gap-2 shrink-0 relative group" style={{ width: RING }}>
      <button
        onClick={onClick}
        aria-label={`${story.displayName}'s story${viewed ? "" : ", new"}`}
        className="relative flex items-center justify-center rounded-full overflow-hidden transition-transform active:scale-95"
        style={{ width: RING, height: RING }}
      >
        {viewed ? (
          <span
            className="absolute rounded-full"
            style={{ inset: 7, boxShadow: "0 0 0 1.5px var(--text-6)" }}
          />
        ) : (
          // eslint-disable-next-line @next/next/no-img-element
          <img
            src="/login-image/ortists-badge.png"
            alt=""
            aria-hidden="true"
            className="absolute inset-0 w-full h-full object-contain"
          />
        )}
        {/* eslint-disable-next-line @next/next/no-img-element */}
        <img
          src={story.avatar}
          alt=""
          className="relative rounded-full object-cover"
          style={{
            width: AVATAR,
            height: AVATAR,
            background: "var(--bg-muted)",
            boxShadow: viewed ? undefined : "0 0 0 2px var(--bg)",
            opacity: viewed ? 0.7 : 1,
          }}
        />
      </button>

      {canDelete && onDelete && (
        <button
          onClick={e => { e.stopPropagation(); onDelete(); }}
          aria-label="Delete my story"
          className="absolute top-0 right-0 w-5 h-5 rounded-full flex items-center justify-center opacity-0 group-hover:opacity-100 focus-visible:opacity-100 transition-opacity"
          style={{ background: "#E5484D", boxShadow: "0 0 0 2px var(--bg)" }}
        >
          <X size={12} color="#fff" strokeWidth={2} />
        </button>
      )}

      <span className="text-[11px] text-center truncate w-full" style={{ color: viewed ? "var(--text-5)" : "var(--text-3)" }}>
        {story.displayName.split(" ")[0]}
      </span>
    </div>
  );
}
