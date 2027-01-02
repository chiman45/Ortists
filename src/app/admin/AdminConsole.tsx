"use client";

import Link from "next/link";
import { useCallback, useEffect, useState } from "react";
import {
  ArrowLeft, Activity, Briefcase, CircleDashed, FileText, IndianRupee, Image as ImageIcon, LayoutDashboard, MessageSquare, Moon, Package, Sun, Users,
} from "lucide-react";
import { useTheme } from "@/contexts/ThemeContext";
import type { Overview, Tab } from "./types";
import OverviewSection from "./Overview";
import RevenueSection from "./Revenue";
import { ActivitySection, CommentsSection, HiresSection, LogSection, OrdersSection, PostsSection, StoriesSection, UsersSection } from "./sections";
import { ConfirmDialog, api, num, type ConfirmSpec } from "./ui";
import s from "./admin.module.css";

interface NavItem { id: Tab; label: string; icon: React.ComponentType<{ size?: number }> }

const NAV: { group: string | null; items: NavItem[] }[] = [
  { group: null, items: [{ id: "overview", label: "Overview", icon: LayoutDashboard }] },
  { group: "Commerce", items: [
    { id: "orders", label: "Orders",        icon: Package },
    { id: "revenue", label: "Revenue",      icon: IndianRupee },
    { id: "hires",  label: "Hire requests", icon: Briefcase },
  ] },
  { group: "Community", items: [
    { id: "users",    label: "Users",    icon: Users },
    { id: "posts",    label: "Posts",    icon: ImageIcon },
    { id: "comments", label: "Comments", icon: MessageSquare },
    { id: "stories",  label: "Stories",  icon: CircleDashed },
  ] },
  { group: "System", items: [
    { id: "activity", label: "Activity log", icon: Activity },
    { id: "log",      label: "Admin log",    icon: FileText },
  ] },
];

/** Light or dark. Uses the site's own theme setting, so the choice is remembered. */
function ThemeSwitch() {
  const { theme, setTheme } = useTheme();
  const light = theme === "light";
  return (
    <div className={s.segment} role="group" aria-label="Theme">
      <button aria-pressed={light} onClick={e => { if (!light) setTheme("light", e); }}><Sun size={14} />Light</button>
      <button aria-pressed={!light} onClick={e => { if (light) setTheme("dark", e); }}><Moon size={14} />Dark</button>
    </div>
  );
}

/** Overview numbers: also feed the sidebar badges, so the shell owns them. */
function useOverview() {
  const [days, setDays] = useState(30);
  const [nonce, setNonce] = useState(0);
  const [data, setData] = useState<Overview | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [done, setDone] = useState("");
  const request = `${days}|${nonce}`;

  useEffect(() => {
    let cancelled = false;
    api<Overview>(`overview?days=${days}`)
      .then(d => { if (!cancelled) { setData(d); setError(null); } })
      .catch(e => { if (!cancelled) setError(e instanceof Error ? e.message : "Could not load."); })
      .finally(() => { if (!cancelled) setDone(request); });
    return () => { cancelled = true; };
  }, [days, request]);

  const reload = useCallback(() => setNonce(n => n + 1), []);
  return { data, error, loading: done !== request, days, setDays, reload };
}

export default function AdminConsole({ adminName, initialTab }: { adminName: string; initialTab: Tab }) {
  const [tab, setTab] = useState<Tab>(initialTab);
  const [confirmSpec, setConfirmSpec] = useState<ConfirmSpec | null>(null);
  const closeConfirm = useCallback(() => setConfirmSpec(null), []);
  const overview = useOverview();

  // Keep the open tab in the URL (?tab=) so a refresh stays on it
  const go = (t: Tab) => {
    setTab(t);
    window.history.replaceState(null, "", t === "overview" ? "/admin" : `/admin?tab=${t}`);
  };

  // Only work that is waiting on someone gets a badge
  const badge: Partial<Record<Tab, number>> = {
    orders: overview.data?.orders.awaitingShipment,
    hires: overview.data?.hires.pending,
  };
  const section = { confirm: setConfirmSpec, changed: overview.reload };

  return (
    <div className={`${s.shell} h-dvh flex flex-col lg:flex-row overflow-hidden`} style={{ background: "var(--bg)", color: "var(--text-1)" }}>
      {/* Sidebar on desktop, a bar with a scrolling strip of tabs on phones */}
      <div className="lg:w-56 shrink-0 flex flex-col border-b lg:border-b-0 lg:border-r" style={{ borderColor: "var(--border)", background: "var(--bg-raised)" }}>
        <div className="flex items-center gap-2.5 h-12 lg:h-14 px-4 shrink-0">
          {/* eslint-disable-next-line @next/next/no-img-element */}
          <img src="/login-image/ortists-badge.png" alt="" className="w-6 h-6" />
          <span className="t-small font-semibold">Ortists Admin</span>
          <div className="lg:hidden ml-auto"><ThemeSwitch /></div>
          <Link href="/feed" className="lg:hidden t-small" style={{ color: "var(--text-3)" }}>Back to site</Link>
        </div>
        <nav className="flex lg:flex-col gap-0.5 px-2 pb-2 lg:flex-1 overflow-x-auto lg:overflow-y-auto" aria-label="Admin sections">
          {NAV.map(g => (
            <div key={g.group ?? "top"} className="contents">
              {g.group && <p className="hidden lg:block px-2.5 pt-4 pb-1 text-xs" style={{ color: "var(--text-4)" }}>{g.group}</p>}
              {g.items.map(i => (
                <button key={i.id} onClick={() => go(i.id)} aria-current={i.id === tab ? "page" : undefined} className={s.nav}>
                  <i.icon size={15} />{i.label}
                  {!!badge[i.id] && <span className="ml-auto text-xs tabular-nums" style={{ color: "var(--text-3)" }}>{num(badge[i.id]!)}</span>}
                </button>
              ))}
            </div>
          ))}
        </nav>
        <div className="hidden lg:block p-2 shrink-0" style={{ borderTop: "1px solid var(--border)" }}>
          <div className="mb-1"><ThemeSwitch /></div>
          <p className="px-2.5 py-1.5 text-xs truncate" style={{ color: "var(--text-4)" }} title={adminName}>{adminName}</p>
          <Link href="/feed" className={s.nav}><ArrowLeft size={15} />Back to site</Link>
        </div>
      </div>

      <main className="flex-1 min-w-0 min-h-0 flex flex-col">
        {tab === "overview" && <OverviewSection {...overview} go={go} />}
        {tab === "users"    && <UsersSection {...section} />}
        {tab === "posts"    && <PostsSection {...section} />}
        {tab === "comments" && <CommentsSection {...section} />}
        {tab === "stories"  && <StoriesSection {...section} />}
        {tab === "hires"    && <HiresSection {...section} />}
        {tab === "orders"   && <OrdersSection {...section} />}
        {tab === "revenue"  && <RevenueSection {...section} />}
        {tab === "activity" && <ActivitySection />}
        {tab === "log"      && <LogSection />}
      </main>

      {confirmSpec && <ConfirmDialog spec={confirmSpec} onClose={closeConfirm} />}
    </div>
  );
}
