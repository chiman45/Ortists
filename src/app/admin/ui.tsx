"use client";

import { useCallback, useEffect, useLayoutEffect, useRef, useState } from "react";
import { createPortal } from "react-dom";
import { toast } from "sonner";
import { ChevronLeft, ChevronRight, Loader2, MoreHorizontal, RefreshCw, Search, X } from "lucide-react";
import type { Paged } from "./types";
import s from "./admin.module.css";

type Icon = React.ComponentType<{ size?: number; className?: string }>;

// ── Helpers ─────────────────────────────────────────────────────────────────

export const num = (n: number) => n.toLocaleString("en-IN");
export const rupees = (paise: number | null | undefined) => `₹${num(Math.round((paise ?? 0) / 100))}`;

export function ago(when: string | number | null | undefined): string {
  if (!when) return "—";
  const t = typeof when === "number" ? when : new Date(when).getTime();
  const sec = Math.max(0, (Date.now() - t) / 1000);
  if (sec < 60) return "just now";
  if (sec < 3600) return `${Math.floor(sec / 60)}m ago`;
  if (sec < 86400) return `${Math.floor(sec / 3600)}h ago`;
  if (sec < 86400 * 30) return `${Math.floor(sec / 86400)}d ago`;
  return new Date(t).toLocaleDateString("en-IN", { day: "numeric", month: "short", year: "numeric" });
}

/** Relative time, with the exact time on hover. */
export function When({ at }: { at: string | number | null | undefined }) {
  return <span title={at ? new Date(at).toLocaleString("en-IN") : undefined}>{ago(at)}</span>;
}

export async function api<T>(path: string, init?: RequestInit): Promise<T> {
  const res = await fetch(`/api/admin/${path}`, { cache: "no-store", ...init });
  const data = await res.json().catch(() => ({}));
  if (!res.ok) throw new Error((data as { error?: string }).error ?? `Request failed (${res.status})`);
  return data as T;
}

export async function act(resource: string, id: string, body: Record<string, unknown>) {
  return api<{ ok: boolean }>(`${resource}/${encodeURIComponent(id)}`, {
    method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(body),
  });
}

// ── Confirm dialog ──────────────────────────────────────────────────────────

export interface ConfirmSpec {
  title: string; body: string; confirmLabel: string; danger?: boolean;
  /** Ask for an optional reason (sent to the user / kept in the log). */
  withReason?: boolean;
  /** Replaces the label of the reason box. */
  reasonLabel?: string;
  /** Require typing this word before the button enables. */
  typeToConfirm?: string;
  run: (reason: string | null) => Promise<void>;
}
export type Confirm = (spec: ConfirmSpec) => void;

export function ConfirmDialog({ spec, onClose }: { spec: ConfirmSpec; onClose: () => void }) {
  const [reason, setReason] = useState("");
  const [typed, setTyped] = useState("");
  const [busy, setBusy] = useState(false);
  const blocked = !!spec.typeToConfirm && typed.trim() !== spec.typeToConfirm;

  useEffect(() => {
    const onKey = (e: KeyboardEvent) => { if (e.key === "Escape" && !busy) onClose(); };
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [busy, onClose]);

  async function go() {
    if (blocked || busy) return;
    setBusy(true);
    try { await spec.run(reason.trim() || null); onClose(); }
    catch (e) { toast.error(e instanceof Error ? e.message : "That didn't work."); }
    finally { setBusy(false); }
  }

  return (
    <div className="fixed inset-0 z-[60] flex items-end sm:items-center justify-center sm:p-4" role="dialog" aria-modal="true" aria-label={spec.title}
      style={{ background: "rgba(0,0,0,0.6)" }} onClick={() => !busy && onClose()}>
      <div className="w-full sm:max-w-md rounded-t-2xl sm:rounded-lg overflow-hidden"
        style={{ background: "var(--bg-raised)", border: "1px solid var(--border-card)" }} onClick={e => e.stopPropagation()}>
        <div className="flex items-start justify-between gap-3 px-5 pt-4">
          <h2 className="text-base font-semibold" style={{ color: "var(--text-1)" }}>{spec.title}</h2>
          <button onClick={onClose} disabled={busy} aria-label="Close" className="p-1 -mr-1 hover:opacity-70" style={{ color: "var(--text-4)" }}><X size={16} /></button>
        </div>
        <div className="flex flex-col gap-4 px-5 pt-2 pb-5">
          <p className="t-small whitespace-pre-line" style={{ color: "var(--text-3)" }}>{spec.body}</p>
          {spec.withReason && (
            <label className="flex flex-col gap-1.5 text-xs" style={{ color: "var(--text-4)" }}>
              {spec.reasonLabel ?? "Reason (optional, shown to the user and kept in the log)"}
              <textarea value={reason} onChange={e => setReason(e.target.value)} rows={2} maxLength={500}
                className={`${s.field} outline-none resize-none`} style={{ height: "auto", padding: "8px 10px" }} />
            </label>
          )}
          {spec.typeToConfirm && (
            <label className="flex flex-col gap-1.5 text-xs" style={{ color: "var(--text-4)" }}>
              <span>Type <b style={{ color: "var(--text-1)" }}>{spec.typeToConfirm}</b> to confirm</span>
              <input value={typed} onChange={e => setTyped(e.target.value)} autoFocus className={`${s.field} outline-none`} />
            </label>
          )}
        </div>
        <div className="flex gap-2 justify-end px-5 py-3" style={{ borderTop: "1px solid var(--border)" }}>
          <button onClick={onClose} disabled={busy} className={s.btn}>Cancel</button>
          <button onClick={go} disabled={blocked || busy} className={spec.danger ? s.danger : s.primary}>
            {busy && <Loader2 size={14} className="animate-spin" />}{spec.confirmLabel}
          </button>
        </div>
      </div>
    </div>
  );
}

// ── Small pieces ────────────────────────────────────────────────────────────

export type Tone = "neutral" | "good" | "warn" | "bad" | "info";
const DOT: Record<Tone, string> = {
  neutral: "var(--text-5)", good: "var(--positive)", warn: "#D99A2B", bad: "var(--danger)", info: "#5B8DEF",
};

/** A state: coloured dot plus the word, so colour never carries it alone. */
export function Status({ tone = "neutral", children }: { tone?: Tone; children: React.ReactNode }) {
  return (
    <span className="inline-flex items-center gap-2 first-letter:uppercase" style={{ color: "var(--text-2)" }}>
      <span className="w-1.5 h-1.5 rounded-full shrink-0" style={{ background: DOT[tone] }} />
      <span className="first-letter:uppercase inline-block">{children}</span>
    </span>
  );
}

export function Thumb({ src, round }: { src: string | null; round?: boolean }) {
  const cls = `w-8 h-8 shrink-0 ${round ? "rounded-full" : "rounded-sm"}`;
  return src
    // eslint-disable-next-line @next/next/no-img-element
    ? <img src={src} alt="" loading="lazy" className={`${cls} object-cover`} style={{ background: "var(--bg-muted)" }} />
    : <span className={cls} style={{ background: "var(--bg-muted)" }} />;
}

/** First column: picture, name (a link when there is a page) and one quiet line. */
export function Lead({ image, round, title, href, sub }: {
  image?: string | null; round?: boolean; title: string; href?: string | null; sub?: React.ReactNode;
}) {
  return (
    <div className="flex items-center gap-3 min-w-0 max-w-[200px] sm:max-w-[340px]">
      {image !== undefined && <Thumb src={image} round={round} />}
      <div className="min-w-0">
        {href
          ? <a href={href} target="_blank" rel="noopener noreferrer" title={title} className="block truncate font-medium hover:underline underline-offset-2" style={{ color: "var(--text-1)" }}>{title}</a>
          : <span title={title} className="block truncate font-medium" style={{ color: "var(--text-1)" }}>{title}</span>}
        {sub && <span className="block truncate text-xs" style={{ color: "var(--text-4)" }}>{sub}</span>}
      </div>
    </div>
  );
}

export function Select({ value, onChange, options, label }: { value: string; onChange: (v: string) => void; options: [string, string][]; label: string }) {
  return (
    <select value={value} onChange={e => onChange(e.target.value)} aria-label={label} className={`${s.field} outline-none`}>
      {options.map(([v, l]) => <option key={v} value={v}>{l}</option>)}
    </select>
  );
}

export function Empty({ text }: { text: string }) {
  return <p className="px-5 py-16 text-center t-small" style={{ color: "var(--text-4)" }}>{text}</p>;
}

// ── Row menu ────────────────────────────────────────────────────────────────

export interface MenuItem { label: string; icon: Icon; onClick?: () => void; href?: string; danger?: boolean; disabled?: boolean }

export function RowMenu({ label, items }: { label: string; items: (MenuItem | false | null | undefined)[] }) {
  const [at, setAt] = useState<DOMRect | null>(null);
  const btn = useRef<HTMLButtonElement>(null);
  const menu = useRef<HTMLDivElement>(null);
  const list = items.filter((i): i is MenuItem => !!i);

  // Drawn on the body so table cells can't cover or clip it; opens upwards near the bottom edge
  useLayoutEffect(() => {
    const m = menu.current;
    if (!at || !m) return;
    const below = at.bottom + 4 + m.offsetHeight <= window.innerHeight - 8;
    m.style.top = `${below ? at.bottom + 4 : Math.max(8, at.top - 4 - m.offsetHeight)}px`;
    m.style.left = `${Math.max(8, at.right - m.offsetWidth)}px`;
    m.querySelector<HTMLElement>("[role=menuitem]:not(:disabled)")?.focus({ preventScroll: true });
  }, [at]);

  useEffect(() => {
    if (!at) return;
    const close = () => setAt(null);
    const onDown = (e: PointerEvent) => {
      const t = e.target as Node;
      if (!menu.current?.contains(t) && !btn.current?.contains(t)) close();
    };
    const onKey = (e: KeyboardEvent) => {
      if (e.key === "Escape") { close(); btn.current?.focus(); return; }
      if (e.key === "Tab") { close(); return; }
      if (e.key !== "ArrowDown" && e.key !== "ArrowUp") return;
      e.preventDefault();
      const els = [...(menu.current?.querySelectorAll<HTMLElement>("[role=menuitem]:not(:disabled)") ?? [])];
      const i = els.indexOf(document.activeElement as HTMLElement);
      els[(i + (e.key === "ArrowDown" ? 1 : -1) + els.length) % els.length]?.focus();
    };
    document.addEventListener("pointerdown", onDown);
    document.addEventListener("keydown", onKey);
    window.addEventListener("scroll", close, true);
    window.addEventListener("resize", close);
    return () => {
      document.removeEventListener("pointerdown", onDown);
      document.removeEventListener("keydown", onKey);
      window.removeEventListener("scroll", close, true);
      window.removeEventListener("resize", close);
    };
  }, [at]);

  return (
    <>
      <button ref={btn} className={s.iconBtn} style={{ borderColor: "transparent" }} aria-label={`Actions for ${label}`} aria-haspopup="menu" aria-expanded={!!at}
        onClick={() => setAt(at ? null : btn.current!.getBoundingClientRect())}><MoreHorizontal size={16} /></button>
      {at && createPortal(
        <div ref={menu} role="menu" className={s.menu}>
          {list.map((i, n) => {
            const divider = i.danger && n > 0 && !list[n - 1].danger;
            return (
              <div key={i.label} role="none" style={divider ? { borderTop: "1px solid var(--border)", marginTop: 4, paddingTop: 4 } : undefined}>
                {i.href
                  ? <a role="menuitem" href={i.href} target="_blank" rel="noopener noreferrer" className={s.menuItem} onClick={() => setAt(null)}><i.icon size={14} />{i.label}</a>
                  : <button role="menuitem" disabled={i.disabled} className={i.danger ? s.menuDanger : s.menuItem}
                      onClick={() => { setAt(null); i.onClick?.(); }}><i.icon size={14} />{i.label}</button>}
              </div>
            );
          })}
        </div>,
        document.body,
      )}
    </>
  );
}

// ── Paged table ─────────────────────────────────────────────────────────────

export function useDebounced(value: string, ms = 350) {
  const [v, setV] = useState(value);
  useEffect(() => { const t = setTimeout(() => setV(value), ms); return () => clearTimeout(t); }, [value, ms]);
  return v;
}

export function usePaged<T>(resource: string, params: Record<string, string>) {
  const key = JSON.stringify(params);
  const [data, setData] = useState<Paged<T> | null>(null);
  // The page belongs to one set of filters: new filters start again from the first page
  const [at, setAt] = useState({ key, page: 0 });
  const page = at.key === key ? at.page : 0;
  const [nonce, setNonce] = useState(0);
  const [done, setDone] = useState("");
  const [error, setError] = useState<string | null>(null);
  const request = `${key}|${page}|${nonce}`;

  useEffect(() => {
    let cancelled = false;
    const qs = new URLSearchParams({ ...JSON.parse(key), page: String(page) });
    for (const [k, v] of [...qs]) if (!v) qs.delete(k);
    api<Paged<T>>(`${resource}?${qs}`)
      .then(d => { if (!cancelled) { setData(d); setError(null); } })
      .catch(e => { if (!cancelled) setError(e instanceof Error ? e.message : "Could not load."); })
      .finally(() => { if (!cancelled) setDone(request); });
    return () => { cancelled = true; };
  }, [resource, key, page, request]);

  return {
    data, page, error, loading: done !== request,
    setPage: (p: number) => setAt({ key, page: p }),
    reload: () => setNonce(n => n + 1),
  };
}

export interface Column<T> { head: string; cell: (row: T) => React.ReactNode; num?: boolean; menu?: boolean }

export function DataTable<T>({ title, hint, list, rowKey, columns, search, onSearch, placeholder, filters, empty = "Nothing here yet." }: {
  title: string; hint?: string; list: ReturnType<typeof usePaged<T>>; rowKey: (row: T) => string; columns: Column<T>[];
  search?: string; onSearch?: (v: string) => void; placeholder?: string; filters?: React.ReactNode; empty?: string;
}) {
  const { data, page, setPage, loading, error, reload } = list;
  const scroller = useRef<HTMLDivElement>(null);
  const pages = data ? Math.max(1, Math.ceil(data.total / data.pageSize)) : 1;
  const turn = useCallback((p: number) => { setPage(p); scroller.current?.scrollTo({ top: 0 }); }, [setPage]);
  const cls = (c: Column<T>) => c.menu ? s.menuCell : c.num ? s.num : undefined;

  return (
    <section className="flex flex-col flex-1 min-h-0">
      <PageHead title={title} hint={hint}>
        {onSearch && (
          <label className={`${s.field} flex items-center gap-2 flex-1 min-w-[170px] sm:flex-none sm:w-72`}>
            <Search size={14} className="shrink-0" style={{ color: "var(--text-4)" }} />
            <input value={search} onChange={e => onSearch(e.target.value)} placeholder={placeholder ?? "Search"} aria-label={`Search ${title.toLowerCase()}`}
              className="flex-1 min-w-0 bg-transparent outline-none" />
          </label>
        )}
        {filters}
        <RefreshButton loading={loading} onClick={reload} />
      </PageHead>

      <div ref={scroller} className={`${s.scroller} flex-1 min-h-0`} aria-busy={loading}>
        {error ? <Empty text={error} /> : !data ? <Empty text="Loading…" />
          : data.rows.length === 0 ? <Empty text={search ? `No results for “${search}”.` : empty} /> : (
            <table className={s.table}>
              <thead><tr>{columns.map(c => <th key={c.head} scope="col" className={cls(c)}>{c.menu ? <span className="sr-only">{c.head}</span> : c.head}</th>)}</tr></thead>
              <tbody>
                {data.rows.map(r => <tr key={rowKey(r)}>{columns.map(c => <td key={c.head} className={cls(c)}>{c.cell(r)}</td>)}</tr>)}
              </tbody>
            </table>
          )}
      </div>

      {data && data.total > 0 && (
        <footer className="flex items-center justify-between gap-3 h-11 px-5 shrink-0 text-xs" style={{ borderTop: "1px solid var(--border)", color: "var(--text-4)" }}>
          <span className="tabular-nums">{num(data.page * data.pageSize + 1)}–{num(data.page * data.pageSize + data.rows.length)} of {num(data.total)}</span>
          <div className="flex items-center gap-1.5">
            <button onClick={() => turn(Math.max(0, page - 1))} disabled={page === 0} className={s.iconBtn} aria-label="Previous page"><ChevronLeft size={15} /></button>
            <button onClick={() => turn(Math.min(pages - 1, page + 1))} disabled={page >= pages - 1} className={s.iconBtn} aria-label="Next page"><ChevronRight size={15} /></button>
          </div>
        </footer>
      )}
    </section>
  );
}

export function PageHead({ title, hint, children }: { title: string; hint?: string; children?: React.ReactNode }) {
  return (
    <header className="flex flex-col md:flex-row md:items-center justify-between gap-x-6 gap-y-3 px-5 py-3 md:min-h-14 shrink-0" style={{ borderBottom: "1px solid var(--border)" }}>
      <div className="min-w-0">
        <h1 className="text-base font-semibold leading-tight" style={{ color: "var(--text-1)" }}>{title}</h1>
        {hint && <p className="text-xs mt-0.5" style={{ color: "var(--text-4)" }}>{hint}</p>}
      </div>
      <div className="flex flex-wrap md:flex-nowrap items-center gap-2 md:shrink-0">{children}</div>
    </header>
  );
}

export function RefreshButton({ loading, onClick }: { loading: boolean; onClick: () => void }) {
  return <button onClick={onClick} className={s.iconBtn} aria-label="Refresh" title="Refresh"><RefreshCw size={14} className={loading ? "animate-spin" : ""} /></button>;
}
