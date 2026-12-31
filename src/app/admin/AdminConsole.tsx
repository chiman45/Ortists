"use client";

import Link from "next/link";
import { useCallback, useEffect, useRef, useState } from "react";
import { toast } from "sonner";
import {
  Activity, ArrowLeft, Ban, Briefcase, ChevronLeft, ChevronRight, ExternalLink, FileText, Image as ImageIcon,
  LayoutDashboard, Loader2, MessageSquare, Package, RefreshCw, Search, ShieldCheck, Trash2, Truck, Users, X,
  CircleSlash, Tag, UserCheck,
} from "lucide-react";

// ── Types (what /api/admin returns) ─────────────────────────────────────────

type Tab = "overview" | "users" | "posts" | "comments" | "stories" | "hires" | "orders" | "log";

interface Paged<T> { total: number; page: number; pageSize: number; rows: T[]; missing?: boolean }

interface Overview {
  users: { total: number; newThisWeek: number; artists: number; clients: number };
  content: { posts: number; postsThisWeek: number; galleryListings: number; comments: number; commentsToday: number; activeStories: number };
  hires: { pending: number; accepted: number; completed: number; declined: number };
  orders: { awaitingShipment: number; processing: number; shipped: number; delivered: number; unpaid: number; revenuePaise: number };
  messaging: { conversations: number; messagesToday: number };
  activity: { kind: string; id: string; at: string; who: string; text: string; link: string | null; image: string | null }[];
}
interface UserRow {
  clerk_id: string; username: string | null; display_name: string | null; avatar_url: string | null; role: string | null;
  phone: string | null; location: string | null; followers_count: number | null; created_at: string;
  email: string | null; banned: boolean; inClerk: boolean; lastActiveAt: number | null; posts: number;
}
interface PostRow {
  id: string; user_id: string; author_name: string; author_username: string; title: string; image: string | null;
  category: string | null; forSale: boolean; price: string | null; likes: number; comments: number; saves: number; created_at: string;
}
interface CommentRow { id: string; user_id: string; author_name: string; author_avatar: string | null; post_id: string; post_title: string | null; text: string; created_at: string }
interface StoryRow { id: string; user_id: string; author_name: string; author_username: string; image_url: string; created_at: string; expires_at: string; active: boolean }
interface HireRow {
  id: string; project_title: string; client_id: string; client_name: string | null; artist_clerk_id: string | null; artist_name: string;
  budget: number | null; currency: string | null; deadline: string | null; status: string; created_at: string;
}
interface OrderRow {
  id: string; razorpay_order_id: string; razorpay_payment_id: string | null; item_title: string | null; item_image: string | null;
  item_paise: number | null; shipping_paise: number | null; amount_paise: number; status: string; shipping_name: string | null;
  shipping_phone: string | null; shipping_city: string | null; shipping_state: string | null; shipping_pincode: string | null;
  shiprocket_order_id: number | null; awb_code: string | null; courier_name: string | null; tracking_url: string | null; created_at: string;
}
interface LogRow { id: string; admin_name: string | null; admin_id: string; action: string; target_type: string; target_id: string; summary: string | null; details: Record<string, unknown>; created_at: string }

// ── Helpers ─────────────────────────────────────────────────────────────────

const rupees = (paise: number | null | undefined) => `₹${Math.round((paise ?? 0) / 100).toLocaleString("en-IN")}`;

function ago(when: string | number | null | undefined): string {
  if (!when) return "—";
  const t = typeof when === "number" ? when : new Date(when).getTime();
  const s = Math.max(0, (Date.now() - t) / 1000);
  if (s < 60) return "just now";
  if (s < 3600) return `${Math.floor(s / 60)}m ago`;
  if (s < 86400) return `${Math.floor(s / 3600)}h ago`;
  if (s < 86400 * 30) return `${Math.floor(s / 86400)}d ago`;
  return new Date(t).toLocaleDateString("en-IN", { day: "numeric", month: "short", year: "numeric" });
}

async function api<T>(path: string, init?: RequestInit): Promise<T> {
  const res = await fetch(`/api/admin/${path}`, { cache: "no-store", ...init });
  const data = await res.json().catch(() => ({}));
  if (!res.ok) throw new Error((data as { error?: string }).error ?? `Request failed (${res.status})`);
  return data as T;
}

async function act(resource: string, id: string, body: Record<string, unknown>) {
  return api<{ ok: boolean }>(`${resource}/${encodeURIComponent(id)}`, {
    method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(body),
  });
}

// ── Confirm dialog ──────────────────────────────────────────────────────────

interface ConfirmSpec {
  title: string; body: string; confirmLabel: string; danger?: boolean;
  /** Ask for an optional reason (sent to the user / kept in the log). */
  withReason?: boolean;
  /** Require typing this word before the button enables. */
  typeToConfirm?: string;
  run: (reason: string | null) => Promise<void>;
}

function ConfirmDialog({ spec, onClose }: { spec: ConfirmSpec; onClose: () => void }) {
  const [reason, setReason] = useState("");
  const [typed, setTyped] = useState("");
  const [busy, setBusy] = useState(false);
  const blocked = !!spec.typeToConfirm && typed.trim() !== spec.typeToConfirm;

  async function go() {
    if (blocked || busy) return;
    setBusy(true);
    try { await spec.run(reason.trim() || null); onClose(); }
    catch (e) { toast.error(e instanceof Error ? e.message : "That didn't work."); }
    finally { setBusy(false); }
  }

  return (
    <div className="fixed inset-0 z-[60] flex items-end sm:items-center justify-center p-0 sm:p-4" role="dialog" aria-modal="true"
      style={{ background: "rgba(0,0,0,0.6)", backdropFilter: "blur(4px)" }} onClick={() => !busy && onClose()}>
      <div className="w-full sm:max-w-md rounded-t-2xl sm:rounded-2xl p-5 sm:p-6 flex flex-col gap-4"
        style={{ background: "var(--bg-raised, var(--bg))", border: "1px solid var(--border-card)" }} onClick={e => e.stopPropagation()}>
        <div className="flex items-start justify-between gap-3">
          <h2 className="text-lg font-semibold" style={{ color: "var(--text-1)" }}>{spec.title}</h2>
          <button onClick={onClose} disabled={busy} aria-label="Close" className="p-1 rounded-lg hover:opacity-70" style={{ color: "var(--text-4)" }}><X size={18} /></button>
        </div>
        <p className="text-sm leading-relaxed whitespace-pre-line" style={{ color: "var(--text-3)" }}>{spec.body}</p>
        {spec.withReason && (
          <label className="flex flex-col gap-1.5 text-xs" style={{ color: "var(--text-4)" }}>
            Reason (optional — shown to the user and kept in the log)
            <textarea value={reason} onChange={e => setReason(e.target.value)} rows={2} maxLength={500}
              className="rounded-xl px-3 py-2 text-sm outline-none resize-none"
              style={{ background: "var(--bg-input)", border: "1px solid var(--border)", color: "var(--text-1)" }} />
          </label>
        )}
        {spec.typeToConfirm && (
          <label className="flex flex-col gap-1.5 text-xs" style={{ color: "var(--text-4)" }}>
            Type <b style={{ color: "var(--text-1)" }}>{spec.typeToConfirm}</b> to confirm
            <input value={typed} onChange={e => setTyped(e.target.value)} autoFocus
              className="rounded-xl px-3 py-2 text-sm outline-none"
              style={{ background: "var(--bg-input)", border: "1px solid var(--border)", color: "var(--text-1)" }} />
          </label>
        )}
        <div className="flex gap-2 justify-end">
          <button onClick={onClose} disabled={busy} className="px-4 py-2 rounded-full text-sm font-medium"
            style={{ background: "var(--bg-subtle)", color: "var(--text-2)", border: "1px solid var(--border)" }}>Cancel</button>
          <button onClick={go} disabled={blocked || busy}
            className="px-4 py-2 rounded-full text-sm font-semibold flex items-center gap-2 disabled:opacity-40"
            style={spec.danger ? { background: "var(--danger, #DC2626)", color: "#fff" } : { background: "var(--buy-bg)", color: "var(--buy-text)" }}>
            {busy && <Loader2 size={14} className="animate-spin" />}{spec.confirmLabel}
          </button>
        </div>
      </div>
    </div>
  );
}

// ── Small UI pieces ─────────────────────────────────────────────────────────

function Stat({ label, value, sub }: { label: string; value: string | number; sub?: string }) {
  return (
    <div className="rounded-2xl p-4 flex flex-col gap-1" style={{ background: "var(--bg-card)", border: "1px solid var(--border-card)" }}>
      <span className="text-xs" style={{ color: "var(--text-4)" }}>{label}</span>
      <span className="text-2xl font-semibold tabular-nums" style={{ color: "var(--text-1)" }}>{typeof value === "number" ? value.toLocaleString("en-IN") : value}</span>
      {sub && <span className="text-xs" style={{ color: "var(--text-5)" }}>{sub}</span>}
    </div>
  );
}

function Pill({ children, tone = "neutral" }: { children: React.ReactNode; tone?: "neutral" | "good" | "warn" | "bad" | "accent" }) {
  const map = {
    neutral: { background: "var(--bg-subtle)", color: "var(--text-3)" },
    good:    { background: "rgba(34,197,94,0.12)", color: "var(--positive, #22C55E)" },
    warn:    { background: "rgba(234,179,8,0.14)", color: "#EAB308" },
    bad:     { background: "rgba(239,68,68,0.12)", color: "var(--danger, #EF4444)" },
    accent:  { background: "var(--accent-soft)", color: "var(--accent)" },
  } as const;
  return <span className="inline-flex items-center gap-1 px-2 py-0.5 rounded-full text-[11px] font-medium whitespace-nowrap" style={map[tone]}>{children}</span>;
}

function ActionBtn({ onClick, icon: Icon, label, danger, disabled }: {
  onClick: () => void; icon: React.ComponentType<{ size?: number }>; label: string; danger?: boolean; disabled?: boolean;
}) {
  return (
    <button onClick={onClick} disabled={disabled} title={label}
      className="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-full text-xs font-medium transition-opacity hover:opacity-80 disabled:opacity-40 whitespace-nowrap"
      style={danger
        ? { background: "rgba(239,68,68,0.1)", color: "var(--danger, #EF4444)", border: "1px solid rgba(239,68,68,0.25)" }
        : { background: "var(--bg-subtle)", color: "var(--text-2)", border: "1px solid var(--border)" }}>
      <Icon size={13} />{label}
    </button>
  );
}

function LinkAction({ href, icon: Icon, label }: { href: string; icon: React.ComponentType<{ size?: number }>; label: string }) {
  return (
    <a href={href} target="_blank" rel="noopener noreferrer" title={label}
      className="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-full text-xs font-medium transition-opacity hover:opacity-80 whitespace-nowrap"
      style={{ background: "var(--bg-subtle)", color: "var(--text-2)", border: "1px solid var(--border)" }}>
      <Icon size={13} />{label}
    </a>
  );
}

function Thumb({ src, round }: { src: string | null; round?: boolean }) {
  return src
    // eslint-disable-next-line @next/next/no-img-element
    ? <img src={src} alt="" className={`w-11 h-11 object-cover shrink-0 ${round ? "rounded-full" : "rounded-lg"}`} style={{ background: "var(--bg-muted)" }} />
    : <span className={`w-11 h-11 shrink-0 ${round ? "rounded-full" : "rounded-lg"}`} style={{ background: "var(--bg-muted)" }} />;
}

function Row({ children }: { children: React.ReactNode }) {
  return (
    <li className="flex flex-col md:flex-row md:items-center gap-3 px-4 py-3.5" style={{ borderTop: "1px solid var(--border)" }}>
      {children}
    </li>
  );
}

function Empty({ text }: { text: string }) {
  return <p className="px-4 py-10 text-center text-sm" style={{ color: "var(--text-5)" }}>{text}</p>;
}

// ── Generic paged list loader ───────────────────────────────────────────────

function usePaged<T>(resource: string, params: Record<string, string>) {
  const [data, setData] = useState<Paged<T> | null>(null);
  const [page, setPage] = useState(0);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const key = JSON.stringify(params);
  const lastKey = useRef(key);

  const load = useCallback(async (p: number) => {
    setLoading(true); setError(null);
    try {
      const qs = new URLSearchParams({ ...JSON.parse(key), page: String(p) });
      for (const [k, v] of [...qs]) if (!v) qs.delete(k);
      setData(await api<Paged<T>>(`${resource}?${qs}`));
    } catch (e) {
      setError(e instanceof Error ? e.message : "Could not load.");
    } finally {
      setLoading(false);
    }
  }, [resource, key]);

  // New filters start again from the first page
  useEffect(() => {
    const p = lastKey.current === key ? page : 0;
    lastKey.current = key;
    if (p !== page) { setPage(p); return; }
    void load(p);
  }, [load, page, key]);

  return { data, page, setPage, loading, error, reload: () => load(page) };
}

function ListShell<T>({ title, hint, list, search, onSearch, filters, children }: {
  title: string; hint?: string; list: ReturnType<typeof usePaged<T>>;
  search?: string; onSearch?: (v: string) => void; filters?: React.ReactNode; children: (rows: T[]) => React.ReactNode;
}) {
  const { data, page, setPage, loading, error, reload } = list;
  const pages = data ? Math.max(1, Math.ceil(data.total / data.pageSize)) : 1;
  return (
    <section className="flex flex-col gap-4">
      <div className="flex flex-col sm:flex-row sm:items-end justify-between gap-3">
        <div>
          <h1 className="text-2xl font-semibold" style={{ color: "var(--text-1)" }}>{title}</h1>
          {hint && <p className="text-sm mt-1" style={{ color: "var(--text-4)" }}>{hint}</p>}
        </div>
        <button onClick={reload} className="self-start sm:self-auto inline-flex items-center gap-1.5 text-xs font-medium px-3 py-1.5 rounded-full"
          style={{ background: "var(--bg-subtle)", color: "var(--text-3)", border: "1px solid var(--border)" }}>
          <RefreshCw size={12} className={loading ? "animate-spin" : ""} /> Refresh
        </button>
      </div>
      {(onSearch || filters) && (
        <div className="flex flex-col sm:flex-row gap-2">
          {onSearch && (
            <label className="flex items-center gap-2 flex-1 rounded-full px-4 py-2" style={{ background: "var(--bg-input)", border: "1px solid var(--border)" }}>
              <Search size={15} style={{ color: "var(--text-5)" }} />
              <input value={search} onChange={e => onSearch(e.target.value)} placeholder="Search…"
                className="flex-1 bg-transparent outline-none text-sm" style={{ color: "var(--text-1)" }} />
            </label>
          )}
          {filters}
        </div>
      )}
      <div className="rounded-2xl overflow-hidden" style={{ background: "var(--bg-card)", border: "1px solid var(--border-card)" }}>
        <div className="flex items-center justify-between px-4 py-2.5 text-xs" style={{ color: "var(--text-5)" }}>
          <span>{data ? `${data.total.toLocaleString("en-IN")} total` : " "}</span>
          {loading && <Loader2 size={13} className="animate-spin" />}
        </div>
        {error ? <Empty text={error} /> : data && data.rows.length === 0 ? <Empty text={loading ? "Loading…" : "Nothing here."} /> : data ? children(data.rows) : <Empty text="Loading…" />}
      </div>
      {data && pages > 1 && (
        <div className="flex items-center justify-center gap-3 text-sm" style={{ color: "var(--text-3)" }}>
          <button onClick={() => setPage(Math.max(0, page - 1))} disabled={page === 0} className="p-2 rounded-full disabled:opacity-30" style={{ background: "var(--bg-subtle)" }} aria-label="Previous page"><ChevronLeft size={16} /></button>
          <span className="tabular-nums">Page {page + 1} of {pages}</span>
          <button onClick={() => setPage(Math.min(pages - 1, page + 1))} disabled={page >= pages - 1} className="p-2 rounded-full disabled:opacity-30" style={{ background: "var(--bg-subtle)" }} aria-label="Next page"><ChevronRight size={16} /></button>
        </div>
      )}
    </section>
  );
}

function useDebounced(value: string, ms = 350) {
  const [v, setV] = useState(value);
  useEffect(() => { const t = setTimeout(() => setV(value), ms); return () => clearTimeout(t); }, [value, ms]);
  return v;
}

function Select({ value, onChange, options }: { value: string; onChange: (v: string) => void; options: [string, string][] }) {
  return (
    <select value={value} onChange={e => onChange(e.target.value)} className="rounded-full px-4 py-2 text-sm outline-none"
      style={{ background: "var(--bg-input)", border: "1px solid var(--border)", color: "var(--text-1)" }}>
      {options.map(([v, l]) => <option key={v} value={v}>{l}</option>)}
    </select>
  );
}

type Confirm = (spec: ConfirmSpec) => void;

// ── Sections ────────────────────────────────────────────────────────────────

function OverviewSection({ go }: { go: (t: Tab) => void }) {
  const [data, setData] = useState<Overview | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [loading, setLoading] = useState(true);
  const [nonce, setNonce] = useState(0);
  useEffect(() => {
    let cancelled = false;
    api<Overview>("overview")
      .then(d => { if (!cancelled) { setData(d); setError(null); } })
      .catch(e => { if (!cancelled) setError(e instanceof Error ? e.message : "Could not load."); })
      .finally(() => { if (!cancelled) setLoading(false); });
    return () => { cancelled = true; };
  }, [nonce]);
  const load = () => { setLoading(true); setNonce(n => n + 1); };

  const kindIcon: Record<string, React.ComponentType<{ size?: number }>> = {
    signup: UserCheck, post: ImageIcon, comment: MessageSquare, order: Package, hire: Briefcase, story: Activity,
  };

  return (
    <section className="flex flex-col gap-6">
      <div className="flex items-end justify-between gap-3">
        <div>
          <h1 className="text-2xl font-semibold" style={{ color: "var(--text-1)" }}>Overview</h1>
          <p className="text-sm mt-1" style={{ color: "var(--text-4)" }}>Everything happening on Ortists right now.</p>
        </div>
        <button onClick={load} className="inline-flex items-center gap-1.5 text-xs font-medium px-3 py-1.5 rounded-full"
          style={{ background: "var(--bg-subtle)", color: "var(--text-3)", border: "1px solid var(--border)" }}>
          <RefreshCw size={12} className={loading ? "animate-spin" : ""} /> Refresh
        </button>
      </div>
      {error && <Empty text={error} />}
      {data && (
        <>
          <div className="grid grid-cols-2 lg:grid-cols-4 gap-3">
            <button className="text-left" onClick={() => go("users")}><Stat label="Users" value={data.users.total} sub={`+${data.users.newThisWeek} this week · ${data.users.artists} artists · ${data.users.clients} clients`} /></button>
            <button className="text-left" onClick={() => go("posts")}><Stat label="Posts" value={data.content.posts} sub={`+${data.content.postsThisWeek} this week · ${data.content.galleryListings} for sale`} /></button>
            <button className="text-left" onClick={() => go("orders")}><Stat label="Revenue received" value={rupees(data.orders.revenuePaise)} sub={`${data.orders.delivered} delivered · ${data.orders.shipped} shipped`} /></button>
            <button className="text-left" onClick={() => go("hires")}><Stat label="Hire requests" value={data.hires.pending + data.hires.accepted + data.hires.completed + data.hires.declined} sub={`${data.hires.pending} pending · ${data.hires.accepted} active · ${data.hires.completed} done`} /></button>
          </div>
          <div className="grid grid-cols-2 lg:grid-cols-4 gap-3">
            <button className="text-left" onClick={() => go("orders")}><Stat label="Orders needing attention" value={data.orders.awaitingShipment} sub="Paid but not booked with Shiprocket" /></button>
            <Stat label="Orders in transit" value={data.orders.processing + data.orders.shipped} sub={`${data.orders.unpaid} checkouts never paid`} />
            <button className="text-left" onClick={() => go("comments")}><Stat label="Comments" value={data.content.comments} sub={`${data.content.commentsToday} in the last 24 h`} /></button>
            <Stat label="Messages (24 h)" value={data.messaging.messagesToday} sub={`${data.messaging.conversations} conversations · ${data.content.activeStories} live stories`} />
          </div>

          <div className="rounded-2xl overflow-hidden" style={{ background: "var(--bg-card)", border: "1px solid var(--border-card)" }}>
            <h2 className="px-4 pt-4 pb-2 text-sm font-semibold" style={{ color: "var(--text-2)" }}>Live activity</h2>
            {data.activity.length === 0 ? <Empty text="No activity yet." /> : (
              <ul>
                {data.activity.map(a => {
                  const Icon = kindIcon[a.kind] ?? Activity;
                  return (
                    <li key={`${a.kind}-${a.id}`} className="flex items-center gap-3 px-4 py-3" style={{ borderTop: "1px solid var(--border)" }}>
                      <span className="w-8 h-8 rounded-lg flex items-center justify-center shrink-0" style={{ background: "var(--bg-muted)", color: "var(--text-2)" }}><Icon size={14} /></span>
                      <p className="flex-1 min-w-0 text-sm" style={{ color: "var(--text-3)" }}>
                        <b className="font-semibold" style={{ color: "var(--text-1)" }}>{a.who}</b> {a.text}
                      </p>
                      <span className="text-xs shrink-0" style={{ color: "var(--text-5)" }}>{ago(a.at)}</span>
                      {a.link && <Link href={a.link} target="_blank" className="shrink-0 p-1.5 rounded-lg hover:opacity-70" style={{ color: "var(--text-4)" }} aria-label="Open"><ExternalLink size={14} /></Link>}
                    </li>
                  );
                })}
              </ul>
            )}
          </div>
        </>
      )}
    </section>
  );
}

function UsersSection({ confirm }: { confirm: Confirm }) {
  const [search, setSearch] = useState("");
  const q = useDebounced(search);
  const list = usePaged<UserRow>("users", { q });
  return (
    <ListShell title="Users" hint="Ban stops someone signing in at once. Delete removes their account and everything they posted; orders and hire requests stay as records."
      list={list} search={search} onSearch={setSearch}>
      {rows => (
        <ul>
          {rows.map(u => {
            const name = u.display_name || u.username || "Unnamed";
            return (
              <Row key={u.clerk_id}>
                <div className="flex items-center gap-3 flex-1 min-w-0">
                  <Thumb src={u.avatar_url} round />
                  <div className="min-w-0">
                    <div className="flex items-center gap-2 flex-wrap">
                      <span className="text-sm font-semibold truncate" style={{ color: "var(--text-1)" }}>{name}</span>
                      {u.role && <Pill tone="accent">{u.role}</Pill>}
                      {u.banned && <Pill tone="bad">Banned</Pill>}
                      {!u.inClerk && <Pill tone="warn">No login</Pill>}
                    </div>
                    <p className="text-xs truncate" style={{ color: "var(--text-5)" }}>
                      {u.username ? `@${u.username.trim()} · ` : ""}{u.email ?? "no email"}{u.phone ? ` · ${u.phone}` : ""}
                    </p>
                    <p className="text-xs" style={{ color: "var(--text-5)" }}>
                      Joined {ago(u.created_at)} · active {ago(u.lastActiveAt)} · {u.posts} posts · {u.followers_count ?? 0} followers
                    </p>
                  </div>
                </div>
                <div className="flex flex-wrap gap-2 md:justify-end">
                  {u.username && <LinkAction href={`/u/${encodeURIComponent(u.username.trim())}`} icon={ExternalLink} label="Profile" />}
                  {u.banned
                    ? <ActionBtn icon={UserCheck} label="Unban" disabled={!u.inClerk} onClick={() => confirm({
                        title: `Unban ${name}?`, body: "They will be able to sign in again.", confirmLabel: "Unban", withReason: true,
                        run: async r => { await act("users", u.clerk_id, { action: "unban", reason: r }); toast.success(`${name} unbanned`); list.reload(); },
                      })} />
                    : <ActionBtn icon={Ban} label="Ban" danger disabled={!u.inClerk} onClick={() => confirm({
                        title: `Ban ${name}?`, body: "They are signed out everywhere and can't sign in until you unban them. Their posts stay visible — use “Delete content” to remove those.",
                        confirmLabel: "Ban user", danger: true, withReason: true,
                        run: async r => { await act("users", u.clerk_id, { action: "ban", reason: r }); toast.success(`${name} banned`); list.reload(); },
                      })} />}
                  <ActionBtn icon={CircleSlash} label="Delete content" danger onClick={() => confirm({
                    title: `Delete everything ${name} posted?`, body: `All ${u.posts} posts, their comments and stories will be removed for good. The account itself stays.`,
                    confirmLabel: "Delete content", danger: true, withReason: true, typeToConfirm: "DELETE",
                    run: async r => { await act("users", u.clerk_id, { action: "delete_content", reason: r }); toast.success("Content deleted"); list.reload(); },
                  })} />
                  <ActionBtn icon={Trash2} label="Delete account" danger onClick={() => confirm({
                    title: `Delete ${name}'s account?`,
                    body: "This removes their login, profile, posts, comments, stories, likes, follows, cart and addresses. It can't be undone.\nOrders and hire requests are kept as records.",
                    confirmLabel: "Delete account", danger: true, withReason: true, typeToConfirm: "DELETE",
                    run: async r => { await act("users", u.clerk_id, { action: "delete", reason: r }); toast.success("Account deleted"); list.reload(); },
                  })} />
                </div>
              </Row>
            );
          })}
        </ul>
      )}
    </ListShell>
  );
}

function PostsSection({ confirm }: { confirm: Confirm }) {
  const [search, setSearch] = useState("");
  const [kind, setKind] = useState("");
  const q = useDebounced(search);
  const list = usePaged<PostRow>("posts", { q, kind });
  return (
    <ListShell title="Posts" hint="Delete removes a post with its comments, likes and saves. “Take off sale” keeps the post but removes its price." list={list}
      search={search} onSearch={setSearch}
      filters={<Select value={kind} onChange={setKind} options={[["", "All posts"], ["gallery", "For sale"], ["feed", "Feed only"]]} />}>
      {rows => (
        <ul>
          {rows.map(p => (
            <Row key={p.id}>
              <div className="flex items-center gap-3 flex-1 min-w-0">
                <Thumb src={p.image} />
                <div className="min-w-0">
                  <div className="flex items-center gap-2 flex-wrap">
                    <span className="text-sm font-semibold truncate" style={{ color: "var(--text-1)" }}>{p.title}</span>
                    {p.forSale && <Pill tone="accent"><Tag size={10} />{p.price ?? "For sale"}</Pill>}
                  </div>
                  <p className="text-xs truncate" style={{ color: "var(--text-5)" }}>
                    by {p.author_name}{p.author_username ? ` (@${p.author_username})` : ""} · {ago(p.created_at)}
                  </p>
                  <p className="text-xs" style={{ color: "var(--text-5)" }}>{p.likes} likes · {p.comments} comments · {p.saves} saves</p>
                </div>
              </div>
              <div className="flex flex-wrap gap-2 md:justify-end">
                <LinkAction href={`/feed/${p.id}`} icon={ExternalLink} label="Open" />
                {p.forSale && <ActionBtn icon={Tag} label="Take off sale" onClick={() => confirm({
                  title: `Take “${p.title}” off sale?`, body: "The price is removed and it disappears from the gallery and from carts. The post stays in the feed.",
                  confirmLabel: "Take off sale", withReason: true,
                  run: async r => { await act("posts", p.id, { action: "unlist", reason: r }); toast.success("Taken off sale"); list.reload(); },
                })} />}
                <ActionBtn icon={Trash2} label="Delete" danger onClick={() => confirm({
                  title: `Delete “${p.title}”?`, body: "The post, its comments, likes and saves are removed for good. The artist is notified.",
                  confirmLabel: "Delete post", danger: true, withReason: true,
                  run: async r => { await act("posts", p.id, { action: "delete", reason: r }); toast.success("Post deleted"); list.reload(); },
                })} />
              </div>
            </Row>
          ))}
        </ul>
      )}
    </ListShell>
  );
}

function CommentsSection({ confirm }: { confirm: Confirm }) {
  const [search, setSearch] = useState("");
  const q = useDebounced(search);
  const list = usePaged<CommentRow>("comments", { q });
  return (
    <ListShell title="Comments" list={list} search={search} onSearch={setSearch}>
      {rows => (
        <ul>
          {rows.map(c => (
            <Row key={c.id}>
              <div className="flex items-start gap-3 flex-1 min-w-0">
                <Thumb src={c.author_avatar} round />
                <div className="min-w-0">
                  <p className="text-sm whitespace-pre-wrap break-words" style={{ color: "var(--text-1)" }}>{c.text}</p>
                  <p className="text-xs mt-1" style={{ color: "var(--text-5)" }}>{c.author_name} on “{c.post_title ?? "a post"}” · {ago(c.created_at)}</p>
                </div>
              </div>
              <div className="flex flex-wrap gap-2 md:justify-end">
                <LinkAction href={`/feed/${c.post_id}`} icon={ExternalLink} label="Post" />
                <ActionBtn icon={Trash2} label="Delete" danger onClick={() => confirm({
                  title: "Delete this comment?", body: `“${c.text.slice(0, 200)}”`, confirmLabel: "Delete comment", danger: true,
                  run: async () => { await act("comments", c.id, { action: "delete" }); toast.success("Comment deleted"); list.reload(); },
                })} />
              </div>
            </Row>
          ))}
        </ul>
      )}
    </ListShell>
  );
}

function StoriesSection({ confirm }: { confirm: Confirm }) {
  const list = usePaged<StoryRow>("stories", {});
  return (
    <ListShell title="Stories" hint="Stories disappear by themselves after 24 hours." list={list}>
      {rows => (
        <ul>
          {rows.map(s => (
            <Row key={s.id}>
              <div className="flex items-center gap-3 flex-1 min-w-0">
                <Thumb src={s.image_url} />
                <div className="min-w-0">
                  <div className="flex items-center gap-2">
                    <span className="text-sm font-semibold" style={{ color: "var(--text-1)" }}>{s.author_name}</span>
                    {s.active ? <Pill tone="good">Live</Pill> : <Pill>Expired</Pill>}
                  </div>
                  <p className="text-xs" style={{ color: "var(--text-5)" }}>@{s.author_username} · {ago(s.created_at)}</p>
                </div>
              </div>
              <div className="flex flex-wrap gap-2 md:justify-end">
                <LinkAction href={s.image_url} icon={ExternalLink} label="View" />
                <ActionBtn icon={Trash2} label="Delete" danger onClick={() => confirm({
                  title: `Delete this story by ${s.author_name}?`, body: "It is removed straight away.", confirmLabel: "Delete story", danger: true,
                  run: async () => { await act("stories", s.id, { action: "delete" }); toast.success("Story deleted"); list.reload(); },
                })} />
              </div>
            </Row>
          ))}
        </ul>
      )}
    </ListShell>
  );
}

const HIRE_TONE: Record<string, "warn" | "accent" | "good" | "bad"> = { pending: "warn", accepted: "accent", completed: "good", declined: "bad" };

function HiresSection({ confirm }: { confirm: Confirm }) {
  const [search, setSearch] = useState("");
  const [status, setStatus] = useState("");
  const q = useDebounced(search);
  const list = usePaged<HireRow>("hires", { q, status });
  return (
    <ListShell title="Hire requests" hint="Change a request's status to settle a dispute, or delete spam requests." list={list}
      search={search} onSearch={setSearch}
      filters={<Select value={status} onChange={setStatus} options={[["", "All statuses"], ["pending", "Pending"], ["accepted", "Accepted"], ["completed", "Completed"], ["declined", "Declined"]]} />}>
      {rows => (
        <ul>
          {rows.map(h => (
            <Row key={h.id}>
              <div className="flex-1 min-w-0">
                <div className="flex items-center gap-2 flex-wrap">
                  <span className="text-sm font-semibold" style={{ color: "var(--text-1)" }}>{h.project_title}</span>
                  <Pill tone={HIRE_TONE[h.status] ?? "neutral"}>{h.status}</Pill>
                </div>
                <p className="text-xs" style={{ color: "var(--text-5)" }}>
                  {h.client_name ?? "Client"} → {h.artist_name} · {h.budget != null ? `${h.currency === "INR" || !h.currency ? "₹" : `${h.currency} `}${Number(h.budget).toLocaleString("en-IN")}` : "no budget"}
                  {h.deadline ? ` · due ${h.deadline}` : ""} · {ago(h.created_at)}
                </p>
              </div>
              <div className="flex flex-wrap gap-2 md:justify-end items-center">
                <LinkAction href={`/hiring/projects/${h.id}`} icon={ExternalLink} label="Open" />
                <Select value={h.status} onChange={v => confirm({
                  title: `Set “${h.project_title}” to ${v}?`, body: `Status changes from ${h.status} to ${v}. Both people see the new status.`, confirmLabel: "Change status",
                  run: async () => { await act("hires", h.id, { action: "status", value: v }); toast.success("Status changed"); list.reload(); },
                })} options={[["pending", "Pending"], ["accepted", "Accepted"], ["completed", "Completed"], ["declined", "Declined"]]} />
                <ActionBtn icon={Trash2} label="Delete" danger onClick={() => confirm({
                  title: `Delete “${h.project_title}”?`, body: "The hire request is removed for both people. Its chat stays.", confirmLabel: "Delete request", danger: true, typeToConfirm: "DELETE",
                  run: async () => { await act("hires", h.id, { action: "delete" }); toast.success("Hire request deleted"); list.reload(); },
                })} />
              </div>
            </Row>
          ))}
        </ul>
      )}
    </ListShell>
  );
}

const ORDER_TONE: Record<string, "warn" | "accent" | "good" | "bad" | "neutral"> = {
  pending: "neutral", paid: "warn", processing: "accent", shipped: "accent", delivered: "good", failed: "bad", refunded: "bad",
};

function OrdersSection({ confirm }: { confirm: Confirm }) {
  const [search, setSearch] = useState("");
  const [status, setStatus] = useState("");
  const q = useDebounced(search);
  const list = usePaged<OrderRow>("orders", { q, status });
  return (
    <ListShell title="Orders" hint="“Paid” with no Shiprocket booking means the shipment needs a retry. Refunds are made in the Razorpay dashboard — mark the order refunded here afterwards."
      list={list} search={search} onSearch={setSearch}
      filters={<Select value={status} onChange={setStatus} options={[["", "All orders"], ["paid", "Paid · needs shipping"], ["processing", "Processing"], ["shipped", "Shipped"], ["delivered", "Delivered"], ["pending", "Never paid"], ["failed", "Failed"], ["refunded", "Refunded"]]} />}>
      {rows => (
        <ul>
          {rows.map(o => {
            const needsShip = o.status === "paid" && !o.shiprocket_order_id;
            const paidState = !["pending", "failed"].includes(o.status);
            return (
              <Row key={o.id}>
                <div className="flex items-center gap-3 flex-1 min-w-0">
                  <Thumb src={o.item_image} />
                  <div className="min-w-0">
                    <div className="flex items-center gap-2 flex-wrap">
                      <span className="text-sm font-semibold truncate" style={{ color: "var(--text-1)" }}>{o.item_title ?? "Artwork"}</span>
                      <Pill tone={ORDER_TONE[o.status] ?? "neutral"}>{o.status}</Pill>
                      {needsShip && <Pill tone="bad">Not booked</Pill>}
                    </div>
                    <p className="text-xs" style={{ color: "var(--text-5)" }}>
                      {rupees(o.amount_paise)} ({rupees(o.item_paise)} + {rupees(o.shipping_paise)} delivery) · {o.shipping_name ?? "—"}, {o.shipping_city ?? ""} {o.shipping_pincode ?? ""} · {ago(o.created_at)}
                    </p>
                    <p className="text-xs truncate" style={{ color: "var(--text-5)" }}>
                      {o.razorpay_payment_id ?? o.razorpay_order_id}
                      {o.shiprocket_order_id ? ` · Shiprocket #${o.shiprocket_order_id}` : ""}
                      {o.awb_code ? ` · ${o.courier_name ?? "AWB"} ${o.awb_code}` : ""}
                    </p>
                  </div>
                </div>
                <div className="flex flex-wrap gap-2 md:justify-end items-center">
                  {o.tracking_url && <LinkAction href={o.tracking_url} icon={Truck} label="Track" />}
                  {needsShip && <ActionBtn icon={RefreshCw} label="Retry Shiprocket" onClick={() => confirm({
                    title: "Book this shipment with Shiprocket again?", body: "Creates the Shiprocket order, assigns the cheapest courier and books the pickup. The courier charge is taken from the Shiprocket wallet.",
                    confirmLabel: "Retry booking",
                    run: async () => { await act("orders", o.id, { action: "retry_shipping" }); toast.success("Booked with Shiprocket"); list.reload(); },
                  })} />}
                  {paidState && (
                    <Select value="" onChange={v => v && confirm({
                      title: `Mark this order ${v}?`,
                      body: v === "refunded" ? "Only do this after the money has been refunded in the Razorpay dashboard. Marking it here does not move any money." : `Status changes from ${o.status} to ${v}. The buyer sees it on their order page.`,
                      confirmLabel: `Mark ${v}`, danger: v === "refunded",
                      run: async () => { await act("orders", o.id, { action: "status", value: v }); toast.success("Order updated"); list.reload(); },
                    })} options={[["", "Set status…"], ["processing", "Processing"], ["shipped", "Shipped"], ["delivered", "Delivered"], ["refunded", "Refunded"]]} />
                  )}
                </div>
              </Row>
            );
          })}
        </ul>
      )}
    </ListShell>
  );
}

function LogSection() {
  const list = usePaged<LogRow>("log", {});
  return (
    <ListShell title="Admin log" hint="Every action taken in this console, newest first." list={list}>
      {rows => list.data?.missing
        ? <Empty text="The log table doesn't exist yet. Run supabase/migrations/022_admin_actions.sql in the Supabase SQL editor to start recording." />
        : (
          <ul>
            {rows.map(l => (
              <Row key={l.id}>
                <div className="flex-1 min-w-0">
                  <p className="text-sm" style={{ color: "var(--text-1)" }}>{l.summary ?? `${l.action} ${l.target_type} ${l.target_id}`}</p>
                  <p className="text-xs" style={{ color: "var(--text-5)" }}>
                    by {l.admin_name ?? l.admin_id} · {ago(l.created_at)}
                    {typeof l.details?.reason === "string" && l.details.reason ? ` · reason: ${l.details.reason}` : ""}
                  </p>
                </div>
                <Pill>{l.action.replace(/_/g, " ")}</Pill>
              </Row>
            ))}
          </ul>
        )}
    </ListShell>
  );
}

// ── Shell ───────────────────────────────────────────────────────────────────

const TABS: { id: Tab; label: string; icon: React.ComponentType<{ size?: number }> }[] = [
  { id: "overview", label: "Overview",      icon: LayoutDashboard },
  { id: "users",    label: "Users",         icon: Users },
  { id: "posts",    label: "Posts",         icon: ImageIcon },
  { id: "comments", label: "Comments",      icon: MessageSquare },
  { id: "stories",  label: "Stories",       icon: Activity },
  { id: "hires",    label: "Hire requests", icon: Briefcase },
  { id: "orders",   label: "Orders",        icon: Package },
  { id: "log",      label: "Admin log",     icon: FileText },
];

export default function AdminConsole({ adminName, initialTab }: { adminName: string; initialTab: Tab }) {
  const [tab, setTab] = useState<Tab>(initialTab);
  const [confirmSpec, setConfirmSpec] = useState<ConfirmSpec | null>(null);

  // Keep the open tab in the URL (?tab=) so a refresh stays on it
  const go = (t: Tab) => {
    setTab(t);
    window.history.replaceState(null, "", t === "overview" ? "/admin" : `/admin?tab=${t}`);
    window.scrollTo({ top: 0 });
  };

  return (
    <div className="min-h-dvh" style={{ background: "var(--bg)", color: "var(--text-1)" }}>
      <header className="sticky top-0 z-40 flex items-center gap-3 px-4 md:px-6 h-14" style={{ background: "var(--bg-header, var(--bg))", borderBottom: "1px solid var(--border)", backdropFilter: "blur(12px)" }}>
        <Link href="/feed" className="p-1.5 rounded-lg hover:opacity-70" style={{ color: "var(--text-3)" }} aria-label="Back to Ortists"><ArrowLeft size={18} /></Link>
        <ShieldCheck size={18} style={{ color: "var(--accent)" }} />
        <span className="font-semibold">Ortists Admin</span>
        <span className="ml-auto text-xs truncate" style={{ color: "var(--text-5)" }}>Signed in as {adminName}</span>
      </header>

      <div className="flex flex-col lg:flex-row max-w-7xl mx-auto">
        {/* Tabs: sidebar on desktop, scrolling strip on phones */}
        <nav className="lg:w-56 shrink-0 lg:sticky lg:top-14 lg:self-start lg:h-[calc(100dvh-3.5rem)] px-3 py-3 lg:py-6 flex lg:flex-col gap-1 overflow-x-auto"
          style={{ borderBottom: "1px solid var(--border)" }} aria-label="Admin sections">
          {TABS.map(t => {
            const on = t.id === tab;
            return (
              <button key={t.id} onClick={() => go(t.id)} aria-current={on ? "page" : undefined}
                className="flex items-center gap-2.5 px-3 py-2 rounded-xl text-sm font-medium whitespace-nowrap shrink-0 transition-colors"
                style={on ? { background: "var(--accent-soft)", color: "var(--accent)" } : { color: "var(--text-3)" }}>
                <t.icon size={15} />{t.label}
              </button>
            );
          })}
        </nav>

        <main className="flex-1 min-w-0 px-4 md:px-6 py-6 pb-24">
          {tab === "overview" && <OverviewSection go={go} />}
          {tab === "users"    && <UsersSection confirm={setConfirmSpec} />}
          {tab === "posts"    && <PostsSection confirm={setConfirmSpec} />}
          {tab === "comments" && <CommentsSection confirm={setConfirmSpec} />}
          {tab === "stories"  && <StoriesSection confirm={setConfirmSpec} />}
          {tab === "hires"    && <HiresSection confirm={setConfirmSpec} />}
          {tab === "orders"   && <OrdersSection confirm={setConfirmSpec} />}
          {tab === "log"      && <LogSection />}
        </main>
      </div>

      {confirmSpec && <ConfirmDialog spec={confirmSpec} onClose={() => setConfirmSpec(null)} />}
    </div>
  );
}
