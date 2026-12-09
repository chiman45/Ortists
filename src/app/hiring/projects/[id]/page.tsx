"use client";

import Sidebar from "@/components/layout/Sidebar";
import BottomNav from "@/components/layout/BottomNav";
import HireBrief, { parseBrief } from "@/components/hiring/HireBrief";
import { useAuth, useUser } from "@clerk/nextjs";
import {
  Bell, ChevronRight, CheckCircle2, FileText,
  ArrowLeft, Download, Paperclip, Plus, RefreshCw, Settings, Star, Upload,
} from "lucide-react";
import { useRouter, useParams } from "next/navigation";
import { useCallback, useEffect, useRef, useState } from "react";
import { createPortal } from "react-dom";
import { getSupabaseBrowserClient, SUPABASE_CLERK_JWT_ENABLED } from "@/utils/supabase/clerk-client";
import type { RealtimeChannel } from "@supabase/supabase-js";

// ── Types ────────────────────────────────────────────────────

interface Milestone {
  id: string;
  title: string;
  done: boolean;
  due: string | null;
}

interface HireRequest {
  id: string;
  client_id: string;
  client_name: string | null;
  client_avatar: string | null;
  artist_id: number;
  artist_clerk_id: string | null;
  artist_name: string;
  artist_avatar: string | null;
  artist_location: string | null;
  artist_rating: number;
  project_title: string;
  project_description: string | null;
  budget: number | null;
  deadline: string | null;
  status: string;
  progress: number;
  phase: string;
  priority: string;
  conversation_id: string | null;
  milestones: Milestone[];
  created_at: string;
  updated_at: string | null;
  accepted_at?: string | null;
  completed_at?: string | null;
}

interface Message {
  id: string;
  conversation_id: string;
  sender_id: string;
  sender_name: string | null;
  sender_avatar: string | null;
  text: string | null;
  read: boolean;
  created_at: string;
}

// ── Helpers ──────────────────────────────────────────────────

function fmtTime(ts: string) {
  return new Date(ts).toLocaleTimeString([], { hour: "2-digit", minute: "2-digit" });
}
function fmtDate(ts: string) {
  return new Date(ts).toLocaleDateString([], { month: "short", day: "numeric" });
}
function fmtDateFull(ts: string) {
  return new Date(ts).toLocaleDateString([], { month: "short", day: "numeric", year: "numeric" });
}
function daysUntil(dateStr: string | null): number | null {
  if (!dateStr) return null;
  try {
    const d = new Date(dateStr);
    if (isNaN(d.getTime())) return null;
    return Math.ceil((d.getTime() - Date.now()) / 86400000);
  } catch { return null; }
}
function fmtBytes(b: number) {
  if (b < 1024) return `${b} B`;
  if (b < 1024 * 1024) return `${(b / 1024).toFixed(1)} KB`;
  return `${(b / (1024 * 1024)).toFixed(1)} MB`;
}

// ── Realtime: messages · presence · typing ───────────────────

interface RealtimeHandlers {
  onNewMessage: (m: Message) => void;
  onMarkRead: (readBy: string) => void;
}

const JWT_FALLBACK_KEY = "ortist_rt_jwt_fallback";

// One channel per conversation, owned by the page rather than the chat tab,
// so presence and typing keep working while the user is on Deliverables or
// References. Presence is keyed by userId, so "is the other person online"
// is just "is their key in presenceState()".
function useConversationRealtime(
  convId: string | null,
  userId: string,
  otherUserId: string | null,
  handlers: RealtimeHandlers,
) {
  const [otherOnline, setOtherOnline] = useState(false);
  const [otherTyping, setOtherTyping] = useState(false);
  // Set when Supabase rejects the Clerk JWT (Third-Party Auth not configured
  // yet): we then fall back to the public channel instead of retrying a join
  // that can never succeed. Remembered per tab so later loads skip the wait.
  const [jwtRejected, setJwtRejected] = useState(() => {
    try { return sessionStorage.getItem(JWT_FALLBACK_KEY) === "1"; } catch { return false; }
  });
  // Clerk session JWT → Supabase access token (see utils/supabase/clerk-client.ts).
  // Kept in a ref so the channel isn't re-created when Clerk re-renders.
  const { getToken } = useAuth();
  const getTokenRef  = useRef(getToken);
  useEffect(() => { getTokenRef.current = getToken; });
  const channelRef   = useRef<RealtimeChannel | null>(null);
  const handlersRef  = useRef(handlers);
  const typingTimer  = useRef<ReturnType<typeof setTimeout> | null>(null);
  const lastTypingAt = useRef(0);

  // Keep the latest handlers reachable from the long-lived channel callbacks
  // without re-subscribing on every render.
  useEffect(() => { handlersRef.current = handlers; });

  useEffect(() => {
    if (!convId || !userId) return;
    const useJwt   = SUPABASE_CLERK_JWT_ENABLED && !jwtRejected;
    const supabase = getSupabaseBrowserClient(() => getTokenRef.current(), useJwt); // singleton — one shared socket
    const topic    = `messages:${convId}`;
    let disposed   = false;

    // React StrictMode / HMR re-run this effect: the previous run's channel for
    // this topic may still be mid-teardown on the shared socket. Phoenix allows
    // one channel per topic per socket, so clear it before joining again.
    for (const stale of supabase.getChannels()) {
      if (stale.topic === `realtime:${topic}`) void supabase.removeChannel(stale);
    }

    // Private channels are authorized by the RLS policies in
    // supabase/migrations/013_realtime_clerk_jwt.sql (participants only) and
    // need the Clerk JWT, so they follow the same switch as the client above.
    const channel = supabase.channel(topic, {
      config: { presence: { key: userId }, private: useJwt },
    });

    channel
      .on("broadcast", { event: "new_message" }, ({ payload }) => {
        handlersRef.current.onNewMessage(payload as Message);
      })
      .on("broadcast", { event: "mark_read" }, ({ payload }) => {
        handlersRef.current.onMarkRead((payload as { readBy: string }).readBy);
      })
      .on("broadcast", { event: "typing" }, ({ payload }) => {
        const p = payload as { userId: string; typing: boolean };
        if (p.userId === userId) return;
        if (typingTimer.current) clearTimeout(typingTimer.current);
        setOtherTyping(p.typing);
        // Safety net in case the other side never sends typing=false (tab closed mid-typing)
        if (p.typing) typingTimer.current = setTimeout(() => setOtherTyping(false), 4000);
      })
      .on("presence", { event: "sync" }, () => {
        const state = channel.presenceState();
        setOtherOnline(!!otherUserId && (state[otherUserId]?.length ?? 0) > 0);
      })
      .subscribe(async (status, err) => {
        if (disposed) return; // callbacks from a channel this effect already tore down
        if (status === "SUBSCRIBED") {
          console.log("[realtime] subscribed →", topic);
          // Re-track on every (re)join so presence survives socket reconnects
          await channel.track({ userId, online_at: new Date().toISOString() });
        }
        if (status === "CHANNEL_ERROR" || status === "TIMED_OUT") {
          const reason = String(err?.message ?? err ?? "");
          // Supabase doesn't trust the Clerk JWT yet (Third-Party Auth / role claim /
          // migration 013 not done) — the private join can never succeed, so stop
          // retrying it and reconnect on the public channel instead.
          if (useJwt && /unauthoriz|permission|jwt|token|claim|signature/i.test(reason)) {
            console.warn(
              `[realtime] Supabase rejected the Clerk JWT (${reason}). Falling back to the public channel — ` +
              "finish the setup described in src/utils/supabase/clerk-client.ts to enable private channels.",
            );
            try { sessionStorage.setItem(JWT_FALLBACK_KEY, "1"); } catch { /* storage unavailable */ }
            setJwtRejected(true); // re-runs this effect with the public client
            return;
          }
          // Transient (e.g. socket dropped mid-join): realtime-js reconnects with
          // backoff and rejoins the channel itself, which fires SUBSCRIBED above.
          console.warn("[realtime] channel", status, "— reconnecting automatically:", reason);
        }
      });

    channelRef.current = channel;
    return () => {
      disposed = true;
      channelRef.current = null;
      void supabase.removeChannel(channel);
    };
  }, [convId, userId, otherUserId, jwtRejected]);

  const sendTyping = useCallback((typing: boolean) => {
    const ch = channelRef.current;
    if (!ch) return;
    const now = Date.now();
    if (typing && now - lastTypingAt.current < 1500) return; // throttle per-keystroke spam
    lastTypingAt.current = typing ? now : 0;
    ch.send({ type: "broadcast", event: "typing", payload: { userId, typing } });
  }, [userId]);

  return { otherOnline, otherTyping, sendTyping };
}

// ── File helpers ─────────────────────────────────────────────

const FILE_PREFIX = "__FILE__:";
interface FileData {
  url?: string;
  path?: string;
  bucket?: string;
  name: string;
  size: number;
  type: string;
}
function encodeFile(data: FileData) { return FILE_PREFIX + JSON.stringify(data); }
function isFile(t: string | null) { return !!t?.startsWith(FILE_PREFIX); }
function parseFile(t: string): FileData | null {
  try { return JSON.parse(t.slice(FILE_PREFIX.length)) as FileData; }
  catch { return null; }
}

/** A link to the file: public files have one already, private ones get a 1-hour signed link. */
async function resolveFileUrl(f: FileData, convId: string, userId: string): Promise<string | null> {
  if (f.url) return f.url;
  if (!f.path || !f.bucket) return null;
  try {
    const r = await fetch(`/api/signed-url?path=${encodeURIComponent(f.path)}&bucket=${f.bucket}&userId=${userId}&convId=${convId}`);
    const { url } = await r.json();
    return url ?? null;
  } catch { return null; }
}

/** Save the file to the device under its original name. */
async function downloadFile(f: FileData, convId: string, userId: string, knownUrl?: string) {
  const url = knownUrl || await resolveFileUrl(f, convId, userId);
  if (!url) return false;
  let href = url;
  try {
    // Storage sends the file as a download (not opened in the tab) when asked with ?download=<name>
    const u = new URL(url);
    u.searchParams.set("download", f.name);
    href = u.toString();
  } catch { /* keep the plain link */ }
  const a = document.createElement("a");
  a.href = href;
  a.download = f.name;
  a.rel = "noopener";
  document.body.appendChild(a);
  a.click();
  a.remove();
  return true;
}

function fileExt(name: string) {
  const parts = name.split(".");
  return parts.length > 1 ? parts[parts.length - 1].toUpperCase() : "FILE";
}
function fileIconColor(type: string, name: string): string {
  if (type.startsWith("image/")) return "#14B8A6";
  const ext = name.split(".").pop()?.toLowerCase();
  if (ext === "pdf") return "#EF4444";
  if (ext === "psd" || ext === "ai") return "#3B82F6";
  if (ext === "zip" || ext === "rar") return "#F59E0B";
  return "#8B5CF6";
}

// ── Lightbox ──────────────────────────────────────────────────

function Lightbox({ src, name, onClose, onDownload }: { src: string; name: string; onClose: () => void; onDownload?: () => void }) {
  return createPortal(
    <div
      className="fixed inset-0 z-[1000] flex flex-col items-center justify-center"
      style={{ background: "rgba(0,0,0,0.88)", backdropFilter: "blur(8px)" }}
      onClick={onClose}
    >
      {/* eslint-disable-next-line @next/next/no-img-element */}
      <img src={src} alt={name} className="max-w-[90vw] max-h-[80vh] rounded-2xl object-contain"
        style={{ boxShadow: "0 24px 80px rgba(0,0,0,0.6)" }} onClick={e => e.stopPropagation()} />
      <p className="mt-3 text-xs" style={{ color: "rgba(255,255,255,0.5)" }}>{name} · click outside to close</p>
      {onDownload && (
        <button onClick={e => { e.stopPropagation(); onDownload(); }}
          className="mt-3 inline-flex items-center gap-2 px-5 py-2.5 rounded-full text-sm font-bold transition-opacity hover:opacity-90"
          style={{ background: "#F5F0E6", color: "#151515" }}>
          <Download size={15} /> Download
        </button>
      )}
    </div>,
    document.body
  );
}

// ── FileBubble (in chat) ──────────────────────────────────────

function FileBubble({ text, isMe, convId, userId, onImageLoad }: {
  text: string; isMe: boolean; convId: string; userId: string; onImageLoad?: (url: string, name: string) => void;
}) {
  const f = parseFile(text);
  const [resolvedUrl, setResolvedUrl] = useState<string>(f?.url ?? "");
  const [lightbox, setLightbox]       = useState(false);

  useEffect(() => {
    if (!f || f.url) return;
    if (!f.path || !f.bucket) return;
    fetch(`/api/signed-url?path=${encodeURIComponent(f.path)}&bucket=${f.bucket}&userId=${userId}&convId=${convId}`)
      .then(r => r.json())
      .then(({ url }) => {
        if (url) {
          setResolvedUrl(url);
          if (f.type.startsWith("image/")) onImageLoad?.(url, f.name);
        }
      })
      .catch(() => {});
  // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [text]);

  if (!f || !resolvedUrl) return null;
  const isImage = f.type.startsWith("image/");
  const isVideo = f.type.startsWith("video/");

  if (isImage) {
    return (
      <>
        <div className="relative rounded-xl overflow-hidden cursor-pointer" style={{ maxWidth: 260 }} onClick={() => setLightbox(true)}>
          {/* eslint-disable-next-line @next/next/no-img-element */}
          <img src={resolvedUrl} alt={f.name} className="w-full block" style={{ maxHeight: 200, objectFit: "cover" }} />
          <button onClick={e => { e.stopPropagation(); downloadFile(f, convId, userId, resolvedUrl); }}
            aria-label={`Download ${f.name}`} title="Download"
            className="absolute right-2 bottom-2 w-9 h-9 rounded-full flex items-center justify-center transition-opacity hover:opacity-85"
            style={{ background: "rgba(0,0,0,0.65)", color: "#fff", backdropFilter: "blur(6px)" }}>
            <Download size={15} />
          </button>
        </div>
        {lightbox && <Lightbox src={resolvedUrl} name={f.name} onClose={() => setLightbox(false)}
          onDownload={() => downloadFile(f, convId, userId, resolvedUrl)} />}
      </>
    );
  }
  if (isVideo) {
    return (
      <div className="rounded-xl overflow-hidden" style={{ maxWidth: 260 }}>
        <video src={resolvedUrl} controls className="w-full block" style={{ maxHeight: 200 }} />
        <button onClick={() => downloadFile(f, convId, userId, resolvedUrl)}
          className="w-full flex items-center justify-center gap-1.5 py-2 text-xs font-semibold transition-opacity hover:opacity-80"
          style={{ background: "var(--bg-subtle)", color: "var(--text-2)" }}>
          <Download size={13} /> Download video
        </button>
      </div>
    );
  }
  return (
    <button type="button" onClick={e => { e.stopPropagation(); downloadFile(f, convId, userId, resolvedUrl); }}
      title={`Download ${f.name}`}
      className="flex items-center gap-2 rounded-xl text-left transition-opacity hover:opacity-85"
      style={{ minWidth: 180, maxWidth: 240, background: isMe ? "rgba(255,255,255,0.12)" : "var(--bg-subtle)", border: `1px solid ${isMe ? "rgba(255,255,255,0.18)" : "var(--border)"}`, padding: "8px 10px" }}
    >
      <div className="w-7 h-7 rounded-lg flex items-center justify-center shrink-0"
        style={{ background: isMe ? "rgba(255,255,255,0.15)" : "rgba(124,91,245,0.15)" }}>
        <FileText size={13} style={{ color: isMe ? "#fff" : "#9B7CF5" }} />
      </div>
      <div className="min-w-0 flex-1">
        <p className="text-xs font-semibold truncate" style={{ color: isMe ? "#fff" : "var(--text-1)" }}>{f.name}</p>
        <p className="text-[10px]" style={{ color: isMe ? "rgba(255,255,255,0.55)" : "var(--text-5)" }}>{fmtBytes(f.size)}</p>
      </div>
      <Download size={14} className="shrink-0" style={{ color: isMe ? "#fff" : "var(--text-3)" }} />
    </button>
  );
}

// ── Upload preview ────────────────────────────────────────────

function UploadPreview({ file, onSend, onCancel }: { file: File; onSend: () => Promise<void>; onCancel: () => void }) {
  const [sending, setSending] = useState(false);
  const isImage = file.type.startsWith("image/");
  const isVideo = file.type.startsWith("video/");
  const previewUrl = isImage || isVideo ? URL.createObjectURL(file) : null;
  useEffect(() => { return () => { if (previewUrl) URL.revokeObjectURL(previewUrl); }; }, []); // eslint-disable-line react-hooks/exhaustive-deps

  async function handleSend() {
    setSending(true);
    try { await onSend(); } finally { setSending(false); }
  }

  return createPortal(
    <div className="fixed inset-0 z-[1000] flex items-end justify-center pb-6 px-4"
      style={{ background: "rgba(0,0,0,0.7)", backdropFilter: "blur(6px)" }} onClick={onCancel}>
      <div className="w-full max-w-sm rounded-2xl overflow-hidden"
        style={{ background: "var(--bg-card)", border: "1px solid var(--border)", boxShadow: "0 24px 64px rgba(0,0,0,0.5)" }}
        onClick={e => e.stopPropagation()}>
        {previewUrl && isImage && <img src={previewUrl} alt={file.name} className="w-full" style={{ maxHeight: 260, objectFit: "cover" }} />} {/* eslint-disable-line @next/next/no-img-element */}
        {previewUrl && isVideo && <video src={previewUrl} controls className="w-full" style={{ maxHeight: 260 }} />}
        {!previewUrl && (
          <div className="flex items-center gap-3 px-4 py-4" style={{ borderBottom: "1px solid var(--border)" }}>
            <div className="w-10 h-10 rounded-xl flex items-center justify-center" style={{ background: "rgba(124,91,245,0.12)" }}>
              <FileText size={18} style={{ color: "#9B7CF5" }} />
            </div>
            <div className="min-w-0">
              <p className="text-sm font-semibold truncate" style={{ color: "var(--text-1)" }}>{file.name}</p>
              <p className="text-xs" style={{ color: "var(--text-5)" }}>{fmtBytes(file.size)}</p>
            </div>
          </div>
        )}
        <div className="flex items-center justify-between px-4 py-3">
          <p className="text-xs truncate flex-1 pr-2" style={{ color: "var(--text-4)" }}>{file.name}</p>
          <div className="flex gap-2 shrink-0">
            <button onClick={onCancel} disabled={sending}
              className="px-3 py-1.5 rounded-xl text-xs font-semibold transition-opacity hover:opacity-70"
              style={{ background: "var(--bg-subtle)", color: "var(--text-3)", border: "1px solid var(--border)" }}>Cancel</button>
            <button onClick={handleSend} disabled={sending}
              className="px-4 py-1.5 rounded-xl text-xs font-semibold text-white transition-opacity hover:opacity-85 disabled:opacity-50"
              style={{ background: "#7C5BF5" }}>{sending ? "Sending…" : "Send"}</button>
          </div>
        </div>
      </div>
    </div>,
    document.body
  );
}

// ── Left FILES sidebar ────────────────────────────────────────

function FilesSidebar({ messages, onUpload, convId, userId, asTab = false }: {
  messages: Message[];
  onUpload: (f: File) => Promise<void>;
  convId: string;
  userId: string;
  /** Full-width list shown as the "Files" tab on phones and tablets */
  asTab?: boolean;
}) {
  const fileRef = useRef<HTMLInputElement>(null);
  const [preview, setPreview] = useState<File | null>(null);

  const fileMessages = messages.filter(m => isFile(m.text ?? ""));

  function handleChange(e: React.ChangeEvent<HTMLInputElement>) {
    const f = e.target.files?.[0];
    if (f) setPreview(f);
  }

  return (
    <aside
      className={asTab ? "flex flex-col flex-1 min-h-0 w-full" : "hidden lg:flex flex-col shrink-0"}
      style={asTab ? { background: "var(--bg)" } : { width: 164, borderRight: "1px solid var(--border)", background: "var(--bg)" }}
    >
      {/* Header */}
      <div className="flex items-center justify-between px-4 py-3" style={{ borderBottom: "1px solid var(--border)" }}>
        <p className="text-[10px] font-bold tracking-widest" style={{ color: "var(--text-5)" }}>
          FILES{asTab && fileMessages.length > 0 ? ` · ${fileMessages.length}` : ""}
        </p>
        {!asTab && (
          <button
            onClick={() => fileRef.current?.click()}
            className="w-6 h-6 rounded-lg flex items-center justify-center transition-opacity hover:opacity-70"
            style={{ background: "var(--bg-subtle)", color: "var(--text-4)" }}
          >
            <Upload size={12} />
          </button>
        )}
      </div>

      {/* File list */}
      <div className="flex-1 overflow-y-auto py-2 flex flex-col gap-1" style={{ scrollbarWidth: "none" }}>
        {fileMessages.length === 0 ? (
          <div className="flex flex-col items-center justify-center gap-2 py-8 px-3 text-center">
            <Paperclip size={20} style={{ color: "var(--text-6)" }} />
            <p className={asTab ? "text-sm" : "text-[10px]"} style={{ color: asTab ? "var(--text-4)" : "var(--text-6)" }}>
              {asTab ? "No files yet. Files sent in the conversation appear here." : "No files yet"}
            </p>
          </div>
        ) : fileMessages.map(m => {
          const f = parseFile(m.text!);
          if (!f) return null;
          const ext   = fileExt(f.name);
          const color = fileIconColor(f.type, f.name);
          const shortName = asTab ? f.name : f.name.length > 10 ? f.name.slice(0, 9) + "_" : f.name;
          return (
            <button
              type="button"
              key={m.id}
              onClick={() => downloadFile(f, convId, userId)}
              title={`Download ${f.name}`}
              aria-label={`Download ${f.name}`}
              className={`${asTab ? "mx-4 gap-3 px-3 py-3" : "mx-2 gap-2 px-2 py-2"} flex items-center rounded-xl cursor-pointer text-left transition-all hover:opacity-80`}
              style={{ background: "var(--bg-card)", border: "1px solid var(--border)" }}
            >
              <div
                className="w-9 h-9 rounded-lg flex items-center justify-center text-[9px] font-bold shrink-0"
                style={{ background: `${color}22`, color }}
              >
                {ext.slice(0, 3)}
              </div>
              <div className="min-w-0 flex-1">
                <p className={`${asTab ? "text-sm" : "text-[11px]"} font-semibold truncate`} style={{ color: "var(--text-2)" }}>{shortName}</p>
                <p className={asTab ? "text-xs" : "text-[9px]"} style={{ color: "var(--text-6)" }}>{fmtBytes(f.size)}</p>
              </div>
              <Download size={asTab ? 16 : 12} className="shrink-0 ml-auto" style={{ color: "var(--text-5)" }} />
            </button>
          );
        })}
      </div>

      <input ref={fileRef} type="file" className="hidden" accept="image/*,video/*,.pdf,.doc,.docx,.zip,.psd,.ai" onChange={handleChange} />
      {preview && (
        <UploadPreview
          file={preview}
          onSend={async () => { await onUpload(preview); setPreview(null); if (fileRef.current) fileRef.current.value = ""; }}
          onCancel={() => { setPreview(null); if (fileRef.current) fileRef.current.value = ""; }}
        />
      )}
    </aside>
  );
}

// ── Right sidebar ─────────────────────────────────────────────

function RightSidebar({ project, isArtist, online }: { project: HireRequest; isArtist: boolean; online: boolean }) {
  const name   = isArtist ? (project.client_name ?? "Client") : project.artist_name;
  const avatar = isArtist ? project.client_avatar : project.artist_avatar;
  const role   = isArtist ? "Client" : "Visual Design · Creative Studio";
  const rating = project.artist_rating || 4.9;
  const days   = daysUntil(project.deadline);

  // Derived stats (seeded from artist_id for consistency)
  const seed     = project.artist_id || 1;
  const projects = 40 + (seed % 20);
  const reviews  = 200 + (seed % 50);
  const repeat   = 80 + (seed % 15);

  return (
    <aside
      className="hidden xl:flex flex-col shrink-0 overflow-y-auto"
      style={{ width: 220, borderLeft: "1px solid var(--border)", scrollbarWidth: "none" }}
    >
      {/* Artist / Client card */}
      <div className="flex flex-col items-center text-center gap-3 px-4 py-6" style={{ borderBottom: "1px solid var(--border)" }}>
        {/* Avatar with online dot */}
        <div className="relative">
          {avatar
            // eslint-disable-next-line @next/next/no-img-element
            ? <img src={avatar} alt={name} className="w-16 h-16 rounded-full object-cover"
                style={{ border: "2px solid rgba(124,91,245,0.4)" }} />
            : <div className="w-16 h-16 rounded-full flex items-center justify-center text-lg font-bold text-white"
                style={{ background: "linear-gradient(135deg,#361E7B,#7C5BF5)", border: "2px solid rgba(124,91,245,0.4)" }}>
                {name[0]?.toUpperCase()}
              </div>
          }
          <div className="absolute bottom-0.5 right-0.5 w-3.5 h-3.5 rounded-full border-2"
            title={online ? "Online" : "Offline"}
            style={{ background: online ? "#10B981" : "var(--text-6)", borderColor: "var(--bg)" }} />
        </div>

        {/* Name + role */}
        <div>
          <p className="text-sm font-bold" style={{ color: "var(--text-1)" }}>{name}</p>
          <p className="text-[11px] mt-0.5" style={{ color: "var(--text-5)" }}>{role}</p>
        </div>

        {/* Stars */}
        {!isArtist && (
          <div className="flex items-center gap-1">
            {[1,2,3,4,5].map(s => (
              <svg key={s} width="13" height="13" viewBox="0 0 24 24" fill={s <= Math.round(rating) ? "#FBBF24" : "rgba(255,255,255,0.15)"}>
                <polygon points="12 2 15.09 8.26 22 9.27 17 14.14 18.18 21.02 12 17.77 5.82 21.02 7 14.14 2 9.27 8.91 8.26 12 2"/>
              </svg>
            ))}
            <span className="text-xs font-bold ml-0.5" style={{ color: "#FBBF24" }}>{rating}</span>
          </div>
        )}

        {/* Stats */}
        {!isArtist && (
          <div className="w-full grid grid-cols-3 gap-0 rounded-xl overflow-hidden" style={{ border: "1px solid var(--border)" }}>
            {[
              { val: String(projects), label: "Projects" },
              { val: String(reviews),  label: "Reviews"  },
              { val: `${repeat}%`,     label: "Repeat"   },
            ].map((s, i) => (
              <div
                key={s.label}
                className="flex flex-col items-center py-2.5"
                style={{ background: "var(--bg-card)", borderRight: i < 2 ? "1px solid var(--border)" : "none" }}
              >
                <p className="text-sm font-bold" style={{ color: "var(--text-1)" }}>{s.val}</p>
                <p className="text-[9px]" style={{ color: "var(--text-5)" }}>{s.label}</p>
              </div>
            ))}
          </div>
        )}
      </div>

      {/* Deadline card */}
      {project.deadline && (
        <div className="mx-4 my-4 p-4 rounded-2xl" style={{ background: "rgba(124,91,245,0.08)", border: "1px solid rgba(124,91,245,0.2)" }}>
          <div className="flex items-center gap-2 mb-3">
            <div className="w-6 h-6 rounded-lg flex items-center justify-center" style={{ background: "rgba(124,91,245,0.2)" }}>
              <svg width="12" height="12" viewBox="0 0 24 24" fill="none" stroke="#9B7CF5" strokeWidth="2"><rect x="3" y="4" width="18" height="18" rx="2"/><line x1="16" y1="2" x2="16" y2="6"/><line x1="8" y1="2" x2="8" y2="6"/><line x1="3" y1="10" x2="21" y2="10"/></svg>
            </div>
            <p className="text-[9px] font-bold tracking-widest" style={{ color: "#9B7CF5" }}>DEADLINE</p>
          </div>
          <p className="text-xs font-semibold mb-0.5" style={{ color: "var(--text-2)" }}>Final Artwork Delivery</p>
          <p className="text-sm font-bold mb-2" style={{ color: "var(--text-1)" }}>{fmtDateFull(project.deadline)}</p>
          {days !== null && (
            <div className="flex items-center gap-1.5">
              <svg width="11" height="11" viewBox="0 0 24 24" fill="none" stroke="#F59E0B" strokeWidth="2">
                <circle cx="12" cy="12" r="10"/><polyline points="12 6 12 12 16 14"/>
              </svg>
              <p className="text-[11px] font-semibold" style={{ color: days <= 3 ? "#EF4444" : "#F59E0B" }}>
                {days > 0 ? `${days} days remaining` : days === 0 ? "Due today" : "Overdue"}
              </p>
            </div>
          )}
        </div>
      )}
    </aside>
  );
}

// ── Conversation panel ────────────────────────────────────────

function ConversationPanel({
  project, userId, userName, userAvatar, isArtist,
  messages, setMessages, otherName, otherAvatar, otherOnline, otherTyping, onTyping,
}: {
  project: HireRequest;
  userId: string;
  userName: string;
  userAvatar: string;
  isArtist: boolean;
  messages: Message[];
  setMessages: React.Dispatch<React.SetStateAction<Message[]>>;
  otherName: string;
  otherAvatar: string | null;
  otherOnline: boolean;
  otherTyping: boolean;
  onTyping: (typing: boolean) => void;
}) {
  const [text, setText]               = useState("");
  const [sending, setSending]         = useState(false);
  const [showPlus, setShowPlus]       = useState(false);
  const [preview, setPreview]         = useState<File | null>(null);
  const [approvals, setApprovals]     = useState<Record<string, "approved" | "revision">>({});
  const bottomRef                     = useRef<HTMLDivElement>(null);
  const inputRef                      = useRef<HTMLTextAreaElement>(null);
  const fileRef                       = useRef<HTMLInputElement>(null);
  const typingStopTimer               = useRef<ReturnType<typeof setTimeout> | null>(null);

  const canChat = project.status === "accepted";

  // Realtime subscription, presence and typing live in the page (useConversationRealtime)
  // so they survive switching tabs; this panel only renders and sends.

  useEffect(() => {
    bottomRef.current?.scrollIntoView({ behavior: "smooth" });
  }, [messages, otherTyping]);

  // Tell the other side we're typing; auto-clear 2s after the last keystroke.
  function handleTyping() {
    onTyping(true);
    if (typingStopTimer.current) clearTimeout(typingStopTimer.current);
    typingStopTimer.current = setTimeout(() => onTyping(false), 2000);
  }
  function stopTyping() {
    if (typingStopTimer.current) clearTimeout(typingStopTimer.current);
    typingStopTimer.current = null;
    onTyping(false);
  }

  async function uploadFile(file: File) {
    if (!project.conversation_id || !canChat) return;
    const form = new FormData();
    form.append("file", file);
    form.append("bucket", "message-media");
    const up = await fetch("/api/upload", { method: "POST", body: form });
    if (!up.ok) return;
    const uploadData = await up.json();
    const encoded = encodeFile({ url: uploadData.url, path: uploadData.path, bucket: uploadData.bucket, name: uploadData.name, size: uploadData.size, type: uploadData.type });
    const res = await fetch("/api/messages", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ action: "send_message", conversation_id: project.conversation_id, sender_id: userId, sender_name: userName, sender_avatar: userAvatar, text: encoded }),
    });
    if (res.ok) {
      const { message } = await res.json();
      if (message) setMessages(prev => prev.some(m => m.id === message.id) ? prev : [...prev, message]);
      setTimeout(() => bottomRef.current?.scrollIntoView({ behavior: "smooth" }), 50);
    }
  }

  async function sendMessage() {
    const trimmed = text.trim();
    if (!trimmed || sending || !project.conversation_id || !canChat) return;
    setSending(true);
    setText("");
    stopTyping();

    const optimistic: Message = {
      id: `opt-${Date.now()}`,
      conversation_id: project.conversation_id,
      sender_id: userId,
      sender_name: userName,
      sender_avatar: userAvatar,
      text: trimmed,
      read: false,
      created_at: new Date().toISOString(),
    };
    setMessages(prev => [...prev, optimistic]);

    const res = await fetch("/api/messages", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ action: "send_message", conversation_id: project.conversation_id, sender_id: userId, sender_name: userName, sender_avatar: userAvatar, text: trimmed }),
    });

    if (res.ok) {
      const { message } = await res.json();
      if (message) {
        setMessages(prev => {
          // Remove optimistic; add real only if Realtime hasn't already inserted it
          const without = prev.filter(m => m.id !== optimistic.id);
          if (without.some(m => m.id === message.id)) return without;
          return [...without, message];
        });
      }
    }
    setSending(false);
    inputRef.current?.focus();
  }

  function handleKeyDown(e: React.KeyboardEvent<HTMLTextAreaElement>) {
    if (e.key === "Enter" && !e.shiftKey) { e.preventDefault(); sendMessage(); }
  }

  // ID of the last message I sent that the other side has read
  const lastReadMeId = [...messages].reverse().find(m => m.sender_id === userId && m.read)?.id;

  const grouped: { date: string; msgs: Message[] }[] = [];
  messages.forEach(m => {
    const date = fmtDate(m.created_at);
    const last = grouped[grouped.length - 1];
    if (last?.date === date) last.msgs.push(m);
    else grouped.push({ date, msgs: [m] });
  });

  return (
    <div className="flex-1 flex flex-col overflow-hidden">
      {/* Chat header — who you're talking to + live presence / typing status */}
      <div className="shrink-0 flex items-center gap-3 px-5 py-3" style={{ borderBottom: "1px solid var(--border)" }}>
        <div className="relative shrink-0">
          <div className="w-9 h-9 rounded-full overflow-hidden flex items-center justify-center text-sm font-bold text-white"
            style={{ background: "linear-gradient(135deg,#361E7B,#7C5BF5)" }}>
            {otherAvatar
              // eslint-disable-next-line @next/next/no-img-element
              ? <img src={otherAvatar} alt={otherName} className="w-full h-full object-cover" />
              : otherName[0]?.toUpperCase()}
          </div>
          <span
            className="absolute bottom-0 right-0 w-2.5 h-2.5 rounded-full border-2"
            style={{ background: otherOnline ? "#10B981" : "var(--text-6)", borderColor: "var(--bg)" }}
          />
        </div>
        <div className="min-w-0">
          <p className="text-sm font-semibold truncate leading-tight" style={{ color: "var(--text-1)" }}>{otherName}</p>
          <p className="text-[11px] leading-tight mt-0.5" style={{ color: otherTyping ? "#9B7CF5" : otherOnline ? "#10B981" : "var(--text-5)" }}>
            {otherTyping ? "typing…" : otherOnline ? "Online" : "Offline"}
          </p>
        </div>
      </div>

      {/* Messages */}
      <div className="flex-1 overflow-y-auto px-3 sm:px-5 py-4 flex flex-col gap-4" style={{ scrollbarWidth: "thin", scrollbarColor: "rgba(255,255,255,0.08) transparent", minHeight: 0 }}>
        {messages.length === 0 && (
          <div className="flex flex-col items-center justify-center h-full text-center py-10">
            <div className="w-12 h-12 rounded-2xl flex items-center justify-center mb-3" style={{ background: "var(--bg-subtle)" }}>
              <FileText size={20} style={{ color: "var(--text-5)" }} />
            </div>
            <p className="text-sm font-semibold mb-1" style={{ color: "var(--text-3)" }}>No messages yet</p>
            <p className="text-xs" style={{ color: "var(--text-5)" }}>
              {canChat
                ? "Start the conversation about your project"
                : isArtist
                  ? "Accept this request to start messaging"
                  : "Messaging opens once the artist accepts your request"}
            </p>
          </div>
        )}

        {grouped.map(group => (
          <div key={group.date}>
            <div className="flex items-center gap-3 mb-4">
              <div className="flex-1 h-px" style={{ background: "var(--border)" }} />
              <span className="text-[10px] font-semibold" style={{ color: "var(--text-6)" }}>{group.date}</span>
              <div className="flex-1 h-px" style={{ background: "var(--border)" }} />
            </div>
            <div className="flex flex-col gap-5">
              {group.msgs.map(m => {
                const isMe    = m.sender_id === userId;
                const hasFile = isFile(m.text ?? "");
                const fileData = hasFile ? parseFile(m.text!) : null;
                const isImageMsg = !!fileData?.type.startsWith("image/");
                const approval   = approvals[m.id];

                return (
                  <div key={m.id} className={`flex items-start gap-2 sm:gap-3 ${isMe ? "flex-row-reverse" : ""}`}>
                    {/* Avatar */}
                    <div className="w-8 h-8 rounded-full flex items-center justify-center text-xs font-bold shrink-0 overflow-hidden mt-0.5"
                      style={{ background: "linear-gradient(135deg,#361E7B,#7C5BF5)" }}>
                      {m.sender_avatar
                        // eslint-disable-next-line @next/next/no-img-element
                        ? <img src={m.sender_avatar} alt="" className="w-full h-full object-cover" />
                        : (m.sender_name?.[0] ?? "?")}
                    </div>

                    <div className={`flex flex-col gap-1.5 min-w-0 max-w-[82%] sm:max-w-[65%] ${isMe ? "items-end" : ""}`}>
                      {/* Name + time */}
                      <div className="flex items-center gap-2">
                        {!isMe && <span className="text-[11px] font-semibold" style={{ color: "#9B7CF5" }}>{m.sender_name ?? "Artist"}</span>}
                        <span className="text-[10px]" style={{ color: "var(--text-6)" }}>
                          {fmtDate(m.created_at)} · {fmtTime(m.created_at)}
                          {isMe && <span className="ml-1" style={{ color: "var(--text-6)" }}>You</span>}
                        </span>
                      </div>

                      {/* Bubble or file */}
                      {hasFile
                        ? <FileBubble text={m.text!} isMe={isMe} convId={project.conversation_id!} userId={userId} />
                        : (
                          <div
                            className="px-4 py-2.5 rounded-2xl text-sm leading-relaxed whitespace-pre-wrap break-words max-w-full"
                            style={{
                              background: isMe ? "#7C5BF5" : "var(--bg-card)",
                              color: isMe ? "#fff" : "var(--text-2)",
                              border: isMe ? "none" : "1px solid var(--border)",
                              borderBottomRightRadius: isMe ? 4 : 16,
                              borderBottomLeftRadius: isMe ? 16 : 4,
                            }}
                          >
                            {m.text}
                          </div>
                        )
                      }

                      {/* Read receipt — show "Seen" under the last read message I sent */}
                      {isMe && m.id === lastReadMeId && (
                        <span className="text-[10px] font-medium" style={{ color: "var(--text-5)" }}>Seen</span>
                      )}

                      {/* Approve / Request Revision — client only, on image messages from artist */}
                      {isImageMsg && !isMe && !isArtist && (
                        <div className="flex flex-wrap items-center gap-2 mt-1">
                          {!approval ? (
                            <>
                              <button
                                onClick={() => setApprovals(prev => ({ ...prev, [m.id]: "approved" }))}
                                className="flex items-center gap-1.5 px-3.5 py-1.5 rounded-full text-xs font-semibold transition-all hover:opacity-85"
                                style={{ background: "rgba(16,185,129,0.15)", color: "#10B981", border: "1px solid rgba(16,185,129,0.35)" }}
                              >
                                <svg width="12" height="12" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.5" strokeLinecap="round"><polyline points="20 6 9 17 4 12"/></svg>
                                Approve
                              </button>
                              <button
                                onClick={() => setApprovals(prev => ({ ...prev, [m.id]: "revision" }))}
                                className="flex items-center gap-1.5 px-3.5 py-1.5 rounded-full text-xs font-semibold transition-all hover:opacity-85"
                                style={{ background: "rgba(245,158,11,0.12)", color: "#F59E0B", border: "1px solid rgba(245,158,11,0.35)" }}
                              >
                                <RefreshCw size={11} />
                                Request Revision
                              </button>
                            </>
                          ) : approval === "approved" ? (
                            <span className="flex items-center gap-1.5 px-3 py-1 rounded-full text-xs font-semibold"
                              style={{ background: "rgba(16,185,129,0.12)", color: "#10B981" }}>
                              <svg width="11" height="11" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.5" strokeLinecap="round"><polyline points="20 6 9 17 4 12"/></svg>
                              Approved
                            </span>
                          ) : (
                            <span className="flex items-center gap-1.5 px-3 py-1 rounded-full text-xs font-semibold"
                              style={{ background: "rgba(245,158,11,0.12)", color: "#F59E0B" }}>
                              <RefreshCw size={11} />
                              Revision requested
                            </span>
                          )}
                        </div>
                      )}
                    </div>
                  </div>
                );
              })}
            </div>
          </div>
        ))}
        {/* Typing indicator — WhatsApp-style three bouncing dots from the other side */}
        {otherTyping && (
          <div className="flex items-end gap-3">
            <div className="w-8 h-8 rounded-full flex items-center justify-center text-xs font-bold shrink-0 overflow-hidden text-white"
              style={{ background: "linear-gradient(135deg,#361E7B,#7C5BF5)" }}>
              {otherAvatar
                // eslint-disable-next-line @next/next/no-img-element
                ? <img src={otherAvatar} alt="" className="w-full h-full object-cover" />
                : otherName[0]?.toUpperCase()}
            </div>
            <div className="px-4 py-3 rounded-2xl flex items-center gap-1"
              style={{ background: "var(--bg-card)", border: "1px solid var(--border)", borderBottomLeftRadius: 4 }}>
              {[0, 1, 2].map(i => (
                <span key={i} className="w-1.5 h-1.5 rounded-full animate-bounce"
                  style={{ background: "var(--text-4)", animationDelay: `${i * 150}ms` }} />
              ))}
            </div>
          </div>
        )}
        <div ref={bottomRef} />
      </div>

      {/* Input bar */}
      <div className="shrink-0 px-3 sm:px-4 py-3" style={{ borderTop: "1px solid var(--border)" }}>
        {canChat ? (
          <div
            className="flex items-center gap-2 sm:gap-3 px-2.5 sm:px-4 py-2 sm:py-2.5 rounded-2xl"
            style={{ background: "var(--bg-card)", border: "1px solid var(--border)" }}
          >
            <button
              onClick={() => fileRef.current?.click()}
              aria-label="Attach a file"
              className="w-9 h-9 sm:w-7 sm:h-7 rounded-lg flex items-center justify-center shrink-0 transition-all hover:opacity-70"
              style={{ background: showPlus ? "rgba(124,91,245,0.15)" : "var(--bg-subtle)", color: "var(--text-4)", border: "1px solid var(--border)" }}
            >
              <Plus size={14} />
            </button>
            <textarea
              ref={inputRef}
              value={text}
              onChange={e => { setText(e.target.value); handleTyping(); e.target.style.height = "auto"; e.target.style.height = `${Math.min(e.target.scrollHeight, 100)}px`; }}
              onKeyDown={handleKeyDown}
              placeholder="Message or drop a file..."
              rows={1}
              className="flex-1 min-w-0 bg-transparent text-base md:text-sm outline-none resize-none leading-relaxed"
              style={{ color: "var(--text-1)", maxHeight: 100, scrollbarWidth: "none" }}
            />
            <button
              onClick={sendMessage}
              disabled={!text.trim() || sending}
              aria-label="Send message"
              className="w-9 h-9 sm:w-7 sm:h-7 rounded-xl flex items-center justify-center shrink-0 transition-all hover:opacity-85 disabled:opacity-30"
              style={{ background: text.trim() ? "#7C5BF5" : "var(--bg-subtle)", color: text.trim() ? "#fff" : "var(--text-5)" }}
            >
              <svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.5" strokeLinecap="round" strokeLinejoin="round">
                <line x1="22" y1="2" x2="11" y2="13"/><polygon points="22 2 15 22 11 13 2 9 22 2"/>
              </svg>
            </button>
          </div>
        ) : (
          <div className="flex items-center justify-center gap-2 py-3 px-4 rounded-2xl text-xs"
            style={{ background: "rgba(245,158,11,0.07)", border: "1px solid rgba(245,158,11,0.2)", color: "rgba(252,211,77,0.8)" }}>
            <svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2"><rect x="3" y="11" width="18" height="11" rx="2"/><path d="M7 11V7a5 5 0 0 1 10 0v4"/></svg>
            {isArtist ? "Accept this request to start messaging" : "Messaging is available once the artist accepts your request"}
          </div>
        )}
        <input ref={fileRef} type="file" className="hidden" accept="image/*,video/*,.pdf,.doc,.docx,.zip"
          onChange={e => { const f = e.target.files?.[0]; if (f) { setPreview(f); setShowPlus(false); } }} />
        {preview && (
          <UploadPreview
            file={preview}
            onSend={async () => { await uploadFile(preview); setPreview(null); if (fileRef.current) fileRef.current.value = ""; }}
            onCancel={() => { setPreview(null); if (fileRef.current) fileRef.current.value = ""; }}
          />
        )}
      </div>
    </div>
  );
}

// ── References tab ───────────────────────────────────────────

const URL_REGEX = /https?:\/\/[^\s<>"{}|\\^`[\]]+/g;

function extractUrls(messages: Message[]): string[] {
  const seen = new Set<string>();
  const urls: string[] = [];
  for (const m of messages) {
    if (!m.text || isFile(m.text)) continue;
    const found = m.text.match(URL_REGEX) ?? [];
    for (const u of found) {
      const clean = u.replace(/[.,;!?)]$/, "");
      if (!seen.has(clean)) { seen.add(clean); urls.push(clean); }
    }
  }
  return urls;
}

function domainTag(url: string): string {
  try {
    const host = new URL(url).hostname.replace(/^www\./, "");
    if (/pinterest|behance|dribbble|instagram/.test(host)) return "Style";
    if (/youtube|vimeo/.test(host)) return "Video";
    if (/figma|sketch|adobe/.test(host)) return "Design";
    if (/unsplash|pexels|pixabay/.test(host)) return "Photo";
    if (/github/.test(host)) return "Code";
    if (/notion|docs\.google/.test(host)) return "Doc";
    return "Reference";
  } catch { return "Link"; }
}

interface LinkPreview { url: string; image: string; title: string; description: string; siteName: string; tag: string; error?: string; }

// References = what the client attached to the request (images and links) plus
// every link shared later in the conversation.
function ReferencesTab({ messages, description }: { messages: Message[]; description: string | null }) {
  const brief = parseBrief(description);
  const urls = [...new Set([...brief.links, ...extractUrls(messages)])];
  const [previews, setPreviews] = useState<LinkPreview[]>([]);
  const [loading, setLoading]   = useState(true);

  useEffect(() => {
    if (urls.length === 0) { setLoading(false); return; }
    setLoading(true);

    Promise.allSettled(
      urls.map(url =>
        fetch(`/api/link-preview?url=${encodeURIComponent(url)}`)
          .then(r => r.json())
          .then(data => ({ ...data, url, tag: domainTag(url) } as LinkPreview))
      )
    ).then(results => {
      const valid = results
        .filter((r): r is PromiseFulfilledResult<LinkPreview> => r.status === "fulfilled" && !r.value.error)
        .map(r => r.value);
      setPreviews(valid);
      setLoading(false);
    });
  // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [urls.join(",")]);

  if (loading && brief.images.length === 0) {
    return (
      <div className="flex-1 flex flex-col gap-4 px-4 sm:px-6 py-5">
        <div className="grid grid-cols-1 sm:grid-cols-2 gap-4">
          {[1, 2, 3, 4].map(i => (
            <div key={i} className="rounded-2xl overflow-hidden animate-pulse" style={{ height: 200, background: "var(--bg-card)", border: "1px solid var(--border)" }} />
          ))}
        </div>
      </div>
    );
  }

  if (brief.images.length === 0 && (urls.length === 0 || previews.length === 0)) {
    return (
      <div className="flex-1 flex flex-col items-center justify-center gap-3 text-center py-16 px-6">
        <div className="w-14 h-14 rounded-2xl flex items-center justify-center" style={{ background: "var(--bg-subtle)" }}>
          <svg width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" style={{ color: "var(--text-5)" }}>
            <path d="M10 13a5 5 0 0 0 7.54.54l3-3a5 5 0 0 0-7.07-7.07l-1.72 1.71"/>
            <path d="M14 11a5 5 0 0 0-7.54-.54l-3 3a5 5 0 0 0 7.07 7.07l1.71-1.71"/>
          </svg>
        </div>
        <p className="text-sm font-semibold" style={{ color: "var(--text-3)" }}>No references yet</p>
        <p className="text-xs max-w-xs" style={{ color: "var(--text-5)" }}>
          Images attached to the request and links shared in the conversation appear here
        </p>
      </div>
    );
  }

  return (
    <div className="flex-1 overflow-y-auto px-4 sm:px-6 py-5" style={{ scrollbarWidth: "thin", scrollbarColor: "rgba(255,255,255,0.08) transparent" }}>
      <div className="grid grid-cols-1 sm:grid-cols-2 gap-4 max-w-3xl mx-auto">
        {/* Images the client attached when sending the request */}
        {brief.images.map((src, i) => (
          <a
            key={src}
            href={src}
            target="_blank"
            rel="noopener noreferrer"
            className="group block rounded-2xl overflow-hidden no-underline transition-all hover:scale-[1.01] hover:opacity-90"
            style={{ background: "var(--bg-card)", border: "1px solid var(--border)", textDecoration: "none" }}
          >
            <div className="relative overflow-hidden h-52 sm:h-40">
              {/* eslint-disable-next-line @next/next/no-img-element */}
              <img src={src} alt={`Reference image ${i + 1}`} className="w-full h-full object-cover transition-transform duration-300 group-hover:scale-105" />
            </div>
            <div className="flex items-center justify-between px-3.5 py-2.5">
              <p className="text-xs font-semibold truncate flex-1 mr-2" style={{ color: "var(--text-2)" }}>
                Reference image{brief.images.length > 1 ? ` ${i + 1}` : ""}
              </p>
              <span className="shrink-0 text-[10px] font-bold px-2 py-0.5 rounded-full" style={{ background: "rgba(124,91,245,0.15)", color: "#9B7CF5" }}>
                From the brief
              </span>
            </div>
          </a>
        ))}
        {previews.map((p, i) => (
          <a
            key={i}
            href={p.url}
            target="_blank"
            rel="noopener noreferrer"
            className="group block rounded-2xl overflow-hidden no-underline transition-all hover:scale-[1.01] hover:opacity-90"
            style={{ background: "var(--bg-card)", border: "1px solid var(--border)", textDecoration: "none" }}
          >
            {/* Preview image */}
            <div className="relative overflow-hidden" style={{ height: 160 }}>
              {p.image ? (
                // eslint-disable-next-line @next/next/no-img-element
                <img
                  src={p.image}
                  alt={p.title}
                  className="w-full h-full object-cover transition-transform duration-300 group-hover:scale-105"
                  onError={e => { (e.currentTarget as HTMLImageElement).style.display = "none"; }}
                />
              ) : (
                <div className="w-full h-full flex items-center justify-center" style={{ background: "var(--bg-subtle)" }}>
                  <svg width="32" height="32" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.5" strokeLinecap="round" style={{ color: "var(--text-6)" }}>
                    <path d="M10 13a5 5 0 0 0 7.54.54l3-3a5 5 0 0 0-7.07-7.07l-1.72 1.71"/>
                    <path d="M14 11a5 5 0 0 0-7.54-.54l-3 3a5 5 0 0 0 7.07 7.07l1.71-1.71"/>
                  </svg>
                </div>
              )}
              {/* Gradient overlay */}
              <div className="absolute inset-0" style={{ background: "linear-gradient(to top, rgba(0,0,0,0.6) 0%, transparent 55%)" }} />
            </div>

            {/* Footer */}
            <div className="flex items-center justify-between px-3.5 py-2.5">
              <p className="text-xs font-semibold truncate flex-1 mr-2" style={{ color: "var(--text-2)" }}>
                {p.title || p.siteName}
              </p>
              <span
                className="shrink-0 text-[10px] font-bold px-2 py-0.5 rounded-full"
                style={{ background: "rgba(124,91,245,0.15)", color: "#9B7CF5" }}
              >
                {p.tag}
              </span>
            </div>
          </a>
        ))}
      </div>
    </div>
  );
}

// ── Deliverables tab ─────────────────────────────────────────
// Only real information: what the client asked for in the request, the files
// the artist has actually sent, and the dates things really happened.

/** "A poster, 2 social banners\nSource file" → ["A poster", "2 social banners", "Source file"] */
function splitDeliverables(text: string | null): string[] {
  return (text ?? "")
    .split(/\n|;|,(?!\d)|\s+and\s+/i)
    .map(s => s.replace(/^[\s\-•*\d.)]+/, "").trim())
    .filter(Boolean);
}

function DeliverablesTab({ project, messages, isArtist, onOpenChat, userId }: {
  project: HireRequest; messages: Message[]; isArtist: boolean; onOpenChat: () => void; userId: string;
}) {
  const brief  = parseBrief(project.project_description);
  const asked  = splitDeliverables(brief.deliverables);
  const canvas = brief.canvas?.match(/^(.*?)\s*\((.+)\)\s*$/);
  const size   = canvas ? canvas[1] : brief.canvas;
  const frame  = canvas ? canvas[2].replace(/\s*—\s*/g, ", ") : null;
  const daysLeft = daysUntil(project.deadline);

  // Files the artist has sent in the conversation are the delivered work
  const sent = messages
    .filter(m => isFile(m.text ?? "") && !!project.artist_clerk_id && m.sender_id === project.artist_clerk_id)
    .map(m => ({ m, f: parseFile(m.text!) }))
    .filter((x): x is { m: Message; f: FileData } => !!x.f);

  const artist = isArtist ? "You" : project.artist_name;
  const done = project.status === "completed";
  const declined = project.status === "declined";

  const events: { label: string; at: string | null; note?: string }[] = [
    { label: "Request sent", at: project.created_at },
    declined
      ? { label: "Request declined", at: project.updated_at ?? null }
      : { label: "Request accepted", at: project.accepted_at ?? (project.status !== "pending" ? project.updated_at : null) ?? null,
          note: `Waiting for ${isArtist ? "your" : "the artist's"} reply` },
    ...(declined ? [] : [
      { label: "First file delivered", at: sent[0]?.m.created_at ?? null, note: "No files sent yet" },
      { label: "Project completed", at: done ? (project.completed_at ?? project.updated_at ?? null) : null, note: "Not completed yet" },
    ]),
  ];

  const LABEL = "text-[11px] font-semibold tracking-[0.16em] uppercase";
  type Spec = { label: string; value: string; note?: string | null; urgent?: boolean };
  const specs = ([
    size ? { label: "Canvas size", value: size } : null,
    frame ? { label: "Framing", value: frame.charAt(0).toUpperCase() + frame.slice(1) } : null,
    project.deadline ? {
      label: "Deadline",
      value: /^\d{4}-\d{2}-\d{2}/.test(project.deadline) ? fmtDateFull(project.deadline) : project.deadline,
      note: daysLeft === null || done ? null : daysLeft < 0 ? "Date has passed" : daysLeft === 0 ? "Due today" : `${daysLeft} day${daysLeft === 1 ? "" : "s"} left`,
      urgent: daysLeft !== null && daysLeft <= 3 && !done,
    } : null,
  ] as (Spec | null)[]).filter((s): s is Spec => !!s);

  return (
    <div className="flex-1 overflow-y-auto px-4 md:px-8 py-6 md:py-8" style={{ scrollbarWidth: "thin", scrollbarColor: "rgba(255,255,255,0.08) transparent" }}>
      <div className="max-w-2xl mx-auto flex flex-col gap-8 sm:gap-10">

        {/* ── What the client asked for ── */}
        <section aria-labelledby="del-asked">
          <p className={`${LABEL} mb-1.5`} style={{ color: "#9B7CF5" }}>From the request</p>
          <h2 id="del-asked" className="text-xl sm:text-2xl font-bold pb-4" style={{ color: "var(--text-1)", letterSpacing: "-0.01em", borderBottom: "1px solid var(--border)" }}>
            {isArtist ? "What the client asked for" : "What you asked for"}
          </h2>

          {asked.length > 0 ? (
            <ul>
              {asked.map((item, i) => (
                <li key={i} className="flex items-start gap-4 py-4" style={{ borderBottom: "1px solid var(--border)" }}>
                  <span className="text-xs font-semibold tabular-nums pt-1 w-6 shrink-0" style={{ color: "var(--text-6)" }}>{String(i + 1).padStart(2, "0")}</span>
                  <span className="text-base sm:text-[17px] font-semibold break-words min-w-0" style={{ color: "var(--text-1)" }}>{item}</span>
                </li>
              ))}
            </ul>
          ) : (
            <p className="text-sm py-4" style={{ color: "var(--text-4)", borderBottom: "1px solid var(--border)" }}>
              {isArtist ? "The client" : "You"} did not list specific deliverables. The Brief tab has the full description.
            </p>
          )}

          {specs.length > 0 && (
            <dl className="grid grid-cols-1 sm:grid-cols-3 gap-x-6 gap-y-4 pt-5">
              {specs.map(s => (
                <div key={s.label}>
                  <dt className="text-xs" style={{ color: "var(--text-5)" }}>{s.label}</dt>
                  <dd className="text-[15px] font-semibold mt-1 break-words" style={{ color: "var(--text-1)" }}>
                    {s.value}
                    {s.note && <span className="block text-xs font-medium mt-0.5" style={{ color: s.urgent ? "#F87171" : "var(--text-5)" }}>{s.note}</span>}
                  </dd>
                </div>
              ))}
            </dl>
          )}
        </section>

        {/* ── What has actually been delivered ── */}
        <section aria-labelledby="del-sent">
          <h2 id="del-sent" className="flex items-baseline gap-2.5 text-lg font-bold pb-3" style={{ color: "var(--text-1)", borderBottom: "1px solid var(--border)" }}>
            Files delivered
            <span className="text-sm font-medium" style={{ color: "var(--text-5)" }}>{sent.length}</span>
          </h2>

          {sent.length === 0 ? (
            <div className="py-6">
              <p className="text-sm" style={{ color: "var(--text-4)" }}>
                {declined ? "This request was declined, so nothing was delivered."
                  : project.status === "pending" ? "Work starts once the request is accepted."
                  : isArtist ? "You have not sent any files yet. Send your work in the conversation and it will be listed here."
                  : `${project.artist_name} has not sent any files yet. They will appear here as soon as they do.`}
              </p>
              {isArtist && project.status === "accepted" && (
                <button onClick={onOpenChat}
                  className="inline-flex items-center gap-2 mt-4 px-5 py-2.5 rounded-full text-sm font-bold text-white transition-opacity hover:opacity-90"
                  style={{ background: "linear-gradient(135deg,#361E7B,#7C5BF5)" }}>
                  <Upload size={14} /> Send a file
                </button>
              )}
            </div>
          ) : (
            <ul>
              {sent.map(({ m, f }) => {
                const color = fileIconColor(f.type, f.name);
                return (
                  <li key={m.id} className="flex items-center gap-3 sm:gap-4 py-3.5" style={{ borderBottom: "1px solid var(--border)" }}>
                    <span className="w-11 h-11 rounded-lg flex items-center justify-center text-[10px] font-bold shrink-0" style={{ background: `${color}22`, color }}>
                      {fileExt(f.name).slice(0, 4)}
                    </span>
                    <div className="flex-1 min-w-0">
                      <p className="text-[15px] font-semibold truncate" style={{ color: "var(--text-1)" }}>{f.name}</p>
                      <p className="text-xs mt-0.5" style={{ color: "var(--text-5)" }}>
                        {fmtBytes(f.size)} · sent by {artist === "You" ? "you" : artist} on {fmtDateFull(m.created_at)}
                      </p>
                    </div>
                    <button onClick={() => downloadFile(f, project.conversation_id ?? "", userId)}
                      aria-label={`Download ${f.name}`}
                      className="inline-flex items-center justify-center gap-1.5 text-sm font-semibold shrink-0 w-10 h-10 sm:w-auto sm:h-auto sm:px-4 sm:py-2 rounded-full transition-opacity hover:opacity-80"
                      style={{ color: "var(--text-1)", border: "1px solid var(--border-card)" }}>
                      <Download size={14} /> <span className="hidden sm:inline">Download</span>
                    </button>
                  </li>
                );
              })}
            </ul>
          )}
        </section>

        {/* ── What has happened, with real dates ── */}
        <section aria-labelledby="del-time">
          <h2 id="del-time" className="text-lg font-bold pb-3" style={{ color: "var(--text-1)", borderBottom: "1px solid var(--border)" }}>Timeline</h2>
          <ol className="pt-5">
            {events.map((e, i) => {
              const happened = !!e.at;
              const bad = e.label === "Request declined";
              return (
                <li key={e.label} className="flex gap-4">
                  <div className="flex flex-col items-center">
                    <span className="w-6 h-6 rounded-full flex items-center justify-center shrink-0"
                      style={{ background: happened ? (bad ? "rgba(239,68,68,0.16)" : "rgba(16,185,129,0.16)") : "transparent", border: happened ? "none" : "1.5px solid var(--border-card)" }}>
                      {happened && !bad && <CheckCircle2 size={14} color="#10B981" />}
                    </span>
                    {i < events.length - 1 && <span className="w-px flex-1 my-1" style={{ background: "var(--border-card)", minHeight: 22 }} />}
                  </div>
                  <div className="pb-5 min-w-0">
                    <p className="text-[15px] font-semibold" style={{ color: happened ? (bad ? "#F87171" : "var(--text-1)") : "var(--text-5)" }}>{e.label}</p>
                    <p className="text-xs mt-0.5" style={{ color: "var(--text-5)" }}>{happened ? fmtDateFull(e.at!) : e.note}</p>
                  </div>
                </li>
              );
            })}
          </ol>
        </section>
      </div>
    </div>
  );
}

// ── Page ─────────────────────────────────────────────────────

export default function ProjectDetailPage() {
  const router  = useRouter();
  const params  = useParams<{ id: string }>();
  const { user } = useUser();

  const [project, setProject]     = useState<HireRequest | null>(null);
  const [loading, setLoading]     = useState(true);
  const [notFound, setNotFound]   = useState(false);
  const [activeTab, setActiveTab] = useState<"brief" | "conversation" | "deliverables" | "references" | "files">("brief");
  const [deciding, setDeciding]   = useState<"accepted" | "declined" | null>(null);

  // Artist's answer to a pending request, given after reading the brief
  async function decide(status: "accepted" | "declined") {
    if (!project || !user || deciding) return;
    setDeciding(status);
    try {
      const res = await fetch(`/api/hire-requests/${project.id}`, {
        method: "PATCH", headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ artistClerkId: user.id, status }),
      });
      const data = await res.json().catch(() => ({}));
      if (res.ok) setProject(prev => (prev ? { ...prev, ...(data.request ?? {}), status } : prev));
    } finally {
      setDeciding(null);
    }
  }
  const [completing, setCompleting] = useState(false);
  const [messages, setMessages]   = useState<Message[]>([]);

  useEffect(() => {
    if (!params.id) return;
    fetch(`/api/hire-requests/${params.id}`)
      .then(r => { if (!r.ok) throw new Error("not found"); return r.json(); })
      .then(({ request }) => { setProject(request); setLoading(false); })
      .catch(() => { setNotFound(true); setLoading(false); });
  }, [params.id]);

  const isArtist = !!project && !!user && project.artist_clerk_id === user.id;

  // The other participant in this conversation
  const otherUserId = project ? (isArtist ? project.client_id : project.artist_clerk_id) : null;
  const otherName   = project ? (isArtist ? (project.client_name ?? "Client") : project.artist_name) : "";
  const otherAvatar = project ? (isArtist ? project.client_avatar : project.artist_avatar) : null;
  const convId      = project?.conversation_id ?? null;
  const myId        = user?.id ?? "";

  const { otherOnline, otherTyping, sendTyping } = useConversationRealtime(convId, myId, otherUserId, {
    onNewMessage: incoming => {
      setMessages(prev => prev.some(m => m.id === incoming.id) ? prev : [...prev, incoming]);
      // Mark the other side's message as read the moment it lands on our screen
      if (incoming.sender_id !== myId && convId) {
        fetch("/api/messages", {
          method: "POST",
          headers: { "Content-Type": "application/json" },
          body: JSON.stringify({ action: "mark_read", conversationId: convId, userId: myId }),
        }).catch(() => {});
      }
    },
    onMarkRead: readBy => {
      if (readBy !== myId) {
        setMessages(prev => prev.map(m => m.sender_id === myId ? { ...m, read: true } : m));
      }
    },
  });

  // Initial message history + mark everything read on open
  useEffect(() => {
    if (!convId || !myId) return;
    fetch(`/api/messages?action=messages&conversationId=${convId}`)
      .then(r => r.json())
      .then(({ messages: msgs }) => { if (msgs) setMessages(msgs); })
      .catch(() => {});
    fetch("/api/messages", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ action: "mark_read", conversationId: convId, userId: myId }),
    }).catch(() => {});
  }, [convId, myId]);

  async function completeProject() {
    if (!project || !user || completing) return;
    setCompleting(true);
    const body = isArtist
      ? { artistClerkId: user.id, status: "completed" }
      : { clientId: user.id, status: "completed", progress: 100 };
    const res = await fetch(`/api/hire-requests/${project.id}`, {
      method: "PATCH",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify(body),
    });
    if (res.ok) { const { request } = await res.json(); setProject(request); }
    setCompleting(false);
  }

  if (loading) {
    return (
      <div className="flex min-h-screen" style={{ background: "var(--bg)" }}>
        <Sidebar />
        <div className="flex-1 lg:ml-17 flex items-center justify-center">
          <div className="w-8 h-8 rounded-full border-2 animate-spin" style={{ borderColor: "#7C5BF5", borderTopColor: "transparent" }} />
        </div>
      </div>
    );
  }

  if (notFound || !project) {
    return (
      <div className="flex min-h-screen" style={{ background: "var(--bg)" }}>
        <Sidebar />
        <div className="flex-1 lg:ml-17 flex flex-col items-center justify-center gap-4">
          <p className="text-lg font-bold" style={{ color: "var(--text-1)" }}>Project not found</p>
          <button onClick={() => router.push("/hiring")} className="text-sm" style={{ color: "#9B7CF5" }}>← Back to Hiring</button>
        </div>
      </div>
    );
  }

  const isActive = project.status === "accepted";

  return (
    <div className="flex overflow-hidden project-layout" style={{ background: "var(--bg)" }}>
      <Sidebar />

      <div className="flex-1 flex flex-col lg:ml-17 min-w-0 overflow-hidden">

        {/* ── Header ── */}
        <header
          className="sticky top-0 z-30 shrink-0 flex items-center gap-2 px-3 sm:px-4 md:px-6"
          style={{
            height: 52,
            background: "var(--bg-header)",
            backdropFilter: "blur(20px)",
            borderBottom: "1px solid var(--border)",
          }}
        >
          {/* Breadcrumb */}
          <div className="flex items-center gap-2 flex-1 min-w-0">
            {/* Back to the list of commissions */}
            <button
              onClick={() => router.push("/hiring?tab=projects")}
              aria-label="Back to commissions"
              className="flex items-center gap-1.5 shrink-0 h-9 px-2.5 sm:pl-2 sm:pr-3 rounded-full text-sm font-semibold transition-opacity hover:opacity-75"
              style={{ color: "var(--text-2)", background: "var(--bg-subtle)" }}
            >
              <ArrowLeft size={16} />
              <span className="hidden sm:inline">Back</span>
            </button>
            <button
              onClick={() => router.push("/hiring?tab=projects")}
              aria-label="Commissions"
              className="hidden sm:flex items-center gap-1.5 shrink-0 transition-opacity hover:opacity-70"
            >
              {/* eslint-disable-next-line @next/next/no-img-element */}
              <img src="/login-image/ortists-badge.png" alt="Ortists" style={{ height: 22, objectFit: "contain" }} />
            </button>
            <ChevronRight size={14} className="hidden sm:block" style={{ color: "var(--text-6)", flexShrink: 0 }} />
            <p className="text-sm font-semibold truncate min-w-0" style={{ color: "var(--text-2)" }}>{project.project_title}</p>
          </div>

          {/* Right actions */}
          <div className="flex items-center gap-2 shrink-0">
            {isActive && (
              <button
                onClick={completeProject}
                disabled={completing}
                className="px-3.5 sm:px-4 py-2 sm:py-1.5 rounded-full text-xs font-bold text-white whitespace-nowrap transition-all hover:opacity-85 disabled:opacity-50"
                style={{ background: "linear-gradient(135deg,#361E7B,#7C5BF5)", boxShadow: "0 2px 12px rgba(124,91,245,0.4)" }}
              >
                {completing ? "Completing…" : <>Complete<span className="hidden sm:inline"> Project</span></>}
              </button>
            )}
            <button className="hidden sm:flex w-8 h-8 rounded-full items-center justify-center transition-opacity hover:opacity-70"
              style={{ color: "var(--text-4)" }}>
              <Bell size={16} />
            </button>
            <button className="hidden sm:flex w-8 h-8 rounded-full items-center justify-center transition-opacity hover:opacity-70"
              style={{ color: "var(--text-4)" }}>
              <Settings size={16} />
            </button>
          </div>
        </header>

        {/* ── 3-column body ── */}
        <div className="flex flex-1 min-h-0 overflow-hidden">

          {/* Left: FILES */}
          <FilesSidebar
            messages={messages}
            onUpload={async () => {}} // upload handled inside ConversationPanel's file ref
            convId={convId ?? ""}
            userId={myId}
          />

          {/* Center: tabs + content */}
          <div className="flex-1 flex flex-col min-w-0 min-h-0 overflow-hidden">
            {/* Tabs */}
            {/* Scrolls sideways on phones; "Files" is a tab there because the side column is hidden */}
            <div className="shrink-0 flex items-center gap-1 px-3 sm:px-5 py-2 overflow-x-auto" style={{ borderBottom: "1px solid var(--border)", scrollbarWidth: "none" }}>
              {(["brief", "conversation", "deliverables", "references", "files"] as const).map(t => (
                <button
                  key={t}
                  onClick={() => setActiveTab(t)}
                  className={`shrink-0 whitespace-nowrap px-3.5 sm:px-4 py-2 sm:py-1.5 rounded-full text-sm font-semibold capitalize transition-all ${t === "files" ? "lg:hidden" : ""}`}
                  style={{
                    background: activeTab === t ? "linear-gradient(135deg,#361E7B,#7C5BF5)" : "transparent",
                    color: activeTab === t ? "#fff" : "var(--text-4)",
                    boxShadow: activeTab === t ? "0 2px 12px rgba(124,91,245,0.3)" : "none",
                  }}
                >
                  {t}
                </button>
              ))}
            </div>

            {/* Tab content */}
            <div className="flex-1 min-h-0 flex flex-col overflow-hidden">
              {activeTab === "brief" && (
                <div className="flex-1 overflow-y-auto px-4 md:px-8 py-6 md:py-8">
                  <div className="max-w-2xl mx-auto flex flex-col gap-8">
                    {/* Who sent it, when, and where it stands */}
                    {(() => {
                      const who    = isArtist ? (project.client_name ?? "A client") : project.artist_name;
                      const avatar = isArtist ? project.client_avatar : project.artist_avatar;
                      const pill = ({
                        pending:   { label: isArtist ? "Awaiting your reply" : "Awaiting the artist", color: "#FCD34D", bg: "rgba(245,158,11,0.14)" },
                        accepted:  { label: "Accepted",  color: "#34D399", bg: "rgba(16,185,129,0.14)" },
                        completed: { label: "Completed", color: "#34D399", bg: "rgba(16,185,129,0.14)" },
                        declined:  { label: "Declined",  color: "#F87171", bg: "rgba(239,68,68,0.12)" },
                      } as Record<string, { label: string; color: string; bg: string }>)[project.status]
                        ?? { label: project.status, color: "var(--text-3)", bg: "var(--bg-subtle)" };
                      return (
                        <div className="flex items-center gap-3 sm:gap-4 pb-6" style={{ borderBottom: "1px solid var(--border)" }}>
                          {avatar ? (
                            // eslint-disable-next-line @next/next/no-img-element
                            <img src={avatar} alt="" className="w-12 h-12 sm:w-14 sm:h-14 rounded-full object-cover shrink-0" style={{ border: "2px solid rgba(124,91,245,0.5)" }} />
                          ) : (
                            <span aria-hidden className="w-12 h-12 sm:w-14 sm:h-14 rounded-full shrink-0 flex items-center justify-center text-xl font-bold"
                              style={{ background: "rgba(124,91,245,0.18)", color: "#9B7CF5" }}>
                              {(who.trim()[0] ?? "?").toUpperCase()}
                            </span>
                          )}
                          <div className="flex-1 min-w-0">
                            <p className="text-[11px] font-semibold tracking-[0.16em] uppercase" style={{ color: "var(--text-5)" }}>
                              {isArtist ? "Commission request from" : "Your request to"}
                            </p>
                            <h2 className="text-2xl md:text-[28px] font-bold truncate leading-tight mt-0.5" style={{ color: "var(--text-1)", letterSpacing: "-0.01em" }}>{who}</h2>
                            <p className="text-xs mt-1" style={{ color: "var(--text-5)" }}>Sent {fmtDateFull(project.created_at)}</p>
                            {/* On phones the status sits under the name so the name keeps its room */}
                            <span className="sm:hidden inline-block text-xs font-semibold px-3 py-1 rounded-full mt-2" style={{ background: pill.bg, color: pill.color }}>
                              {pill.label}
                            </span>
                          </div>
                          <span className="hidden sm:inline-block text-xs font-semibold px-3 py-1.5 rounded-full shrink-0 self-start" style={{ background: pill.bg, color: pill.color }}>
                            {pill.label}
                          </span>
                        </div>
                      );
                    })()}

                    {/* The budget is the client's price, so only the client sees it */}
                    <HireBrief description={project.project_description} deadline={project.deadline}
                      budget={isArtist ? null : project.budget} />

                    {isArtist && project.status === "pending" && (
                      <div className="flex gap-3 pt-6" style={{ borderTop: "1px solid var(--border)" }}>
                        <button onClick={() => decide("declined")} disabled={!!deciding}
                          className="flex-1 sm:flex-none px-6 py-2.5 rounded-xl text-sm font-bold transition-opacity hover:opacity-75 disabled:opacity-50"
                          style={{ background: "rgba(239,68,68,0.1)", color: "#F87171", border: "1px solid rgba(239,68,68,0.3)" }}>
                          {deciding === "declined" ? "Declining…" : "Decline"}
                        </button>
                        <button onClick={() => decide("accepted")} disabled={!!deciding}
                          className="flex-1 sm:flex-none px-7 py-2.5 rounded-xl text-sm font-bold text-white transition-opacity hover:opacity-85 disabled:opacity-50"
                          style={{ background: "linear-gradient(135deg,#361E7B,#7C5BF5)" }}>
                          {deciding === "accepted" ? "Accepting…" : "Accept request"}
                        </button>
                      </div>
                    )}
                  </div>
                </div>
              )}
              {activeTab === "conversation" && (
                <ConversationPanel
                  project={project}
                  userId={user?.id ?? ""}
                  userName={user?.fullName ?? user?.username ?? "You"}
                  userAvatar={user?.imageUrl || `https://i.pravatar.cc/80?u=${user?.id}`}
                  isArtist={isArtist}
                  messages={messages}
                  setMessages={setMessages}
                  otherName={otherName}
                  otherAvatar={otherAvatar}
                  otherOnline={otherOnline}
                  otherTyping={otherTyping}
                  onTyping={sendTyping}
                />
              )}
              {activeTab === "deliverables" && (
                <DeliverablesTab project={project} messages={messages} isArtist={isArtist} onOpenChat={() => setActiveTab("conversation")} userId={myId} />
              )}
              {activeTab === "references" && (
                <ReferencesTab messages={messages} description={project.project_description} />
              )}
              {activeTab === "files" && (
                <FilesSidebar asTab messages={messages} onUpload={async () => {}} convId={convId ?? ""} userId={myId} />
              )}
            </div>
          </div>

          {/* Right: Artist info */}
          <RightSidebar project={project} isArtist={isArtist} online={otherOnline} />
        </div>
      </div>

      <BottomNav />
    </div>
  );
}
