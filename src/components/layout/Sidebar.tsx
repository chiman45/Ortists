"use client";

import { THEMES, useTheme } from "@/contexts/ThemeContext";
import { useUser, UserButton } from "@clerk/nextjs";
import CreatePostModal from "@/components/create/CreatePostModal";
import { useNotifications } from "@/hooks/useNotifications";
import { CreateIcon, FeedIcon, GalleryIcon, HiringIcon, ProfileIcon } from "@/components/ui/NavIcons";
import { Palette } from "lucide-react";
import Link from "next/link";
import { usePathname } from "next/navigation";
import { useState } from "react";

const NAV_ITEMS: { Icon: React.ComponentType<{ size?: number }>; label: string; href: string }[] = [
  { Icon: FeedIcon,    label: "Feed",    href: "/feed" },
  { Icon: GalleryIcon, label: "Gallery", href: "/gallery" },
  { Icon: HiringIcon,  label: "Hiring",  href: "/hiring" },
  { Icon: ProfileIcon, label: "Profile", href: "/profile" },
];

/** Row height shared by every item in the sidebar */
const ROW = 44;

function Tooltip({ label, children, off = false }: { label: string; children: React.ReactNode; off?: boolean }) {
  const [visible, setVisible] = useState(false);
  if (off) return <div className="flex">{children}</div>;
  return (
    <div
      className="relative flex"
      onMouseEnter={() => setVisible(true)}
      onMouseLeave={() => setVisible(false)}
    >
      {children}
      {visible && (
        <div
          className="absolute left-full ml-3 top-1/2 -translate-y-1/2 z-50 px-2 py-1 rounded-md text-xs font-medium whitespace-nowrap pointer-events-none"
          style={{ background: "var(--text-1)", color: "var(--bg)" }}
        >
          {label}
        </div>
      )}
    </div>
  );
}

function CountBadge({ count }: { count: number }) {
  if (!count) return null;
  return (
    <span
      className="absolute -top-1 -right-1.5 flex items-center justify-center rounded-full text-[10px] font-medium tabular-nums text-white"
      style={{ minWidth: 16, height: 16, padding: "0 4px", background: "#E5484D", boxShadow: "0 0 0 2px var(--bg)" }}
    >
      {count > 99 ? "99+" : count}
    </span>
  );
}

export default function Sidebar() {
  const pathname = usePathname();
  const { theme, setTheme } = useTheme();
  const { user } = useUser();
  const [expanded,   setExpanded]   = useState(false);
  const [createOpen, setCreateOpen] = useState(false);
  const [themeOpen,  setThemeOpen]  = useState(false);
  const { unreadMessages, newLikes } = useNotifications();

  // Badge counts keyed by href
  const badges: Record<string, number> = {
    "/feed":   newLikes,
    "/hiring": unreadMessages,
  };

  const w = expanded ? 220 : 72;

  return (
    <>
    <aside
      className="hidden lg:flex flex-col fixed left-0 top-0 h-full z-40 transition-[width] duration-200 ease-out"
      style={{
        width: w,
        background: "var(--bg-sidebar)",
        backdropFilter: "blur(28px)",
        WebkitBackdropFilter: "blur(28px)",
        borderRight: "1px solid var(--border)",
      }}
    >
      {/* Logo + toggle */}
      {expanded ? (
        <div className="flex items-center justify-between px-3 py-4 shrink-0">
          <Link href="/feed" className="flex items-center gap-2" aria-label="Home">
            {/* eslint-disable-next-line @next/next/no-img-element */}
            <img
              src="/logo.jpeg"
              alt="Ortists"
              style={{ height: 40, width: 40, objectFit: "cover", borderRadius: 10 }}
            />
            <span className="text-[16px] font-medium" style={{ color: "var(--text-1)" }}>
              Ortists
            </span>
          </Link>
          <button
            onClick={() => setExpanded(v => !v)}
            className="flex flex-col gap-1 p-2 rounded-lg transition-colors hover:bg-[var(--bg-hover)] shrink-0"
            aria-label="Collapse sidebar"
          >
            <span className="block w-4 h-0.5 rounded-full" style={{ background: "var(--text-4)" }} />
            <span className="block w-4 h-0.5 rounded-full" style={{ background: "var(--text-4)" }} />
            <span className="block w-4 h-0.5 rounded-full" style={{ background: "var(--text-4)" }} />
          </button>
        </div>
      ) : (
        <div className="flex flex-col items-center py-4 shrink-0">
          <Link href="/feed" aria-label="Home">
            {/* eslint-disable-next-line @next/next/no-img-element */}
            <img
              src="/logo.jpeg"
              alt="Ortists"
              style={{ height: 40, width: 40, objectFit: "cover", borderRadius: 10 }}
            />
          </Link>
        </div>
      )}

      {/* Create button — the one primary action in the sidebar */}
      <div className="px-3 pb-4 shrink-0">
        {!expanded ? (
          <Tooltip label="Create post">
            <button
              onClick={() => setCreateOpen(true)}
              aria-label="Create post"
              className="flex items-center justify-center w-full rounded-[var(--radius-ui)] transition-[opacity,transform] hover:opacity-90 active:scale-[0.97]"
              style={{ height: ROW, background: "var(--buy-bg)", color: "var(--buy-text)" }}
            >
              <CreateIcon size={20} />
            </button>
          </Tooltip>
        ) : (
          <button
            onClick={() => setCreateOpen(true)}
            className="flex items-center gap-2 w-full rounded-[var(--radius-ui)] px-3 transition-[opacity,transform] hover:opacity-90 active:scale-[0.97]"
            style={{ height: ROW, background: "var(--buy-bg)", color: "var(--buy-text)" }}
          >
            <CreateIcon size={20} />
            <span className="text-sm font-medium whitespace-nowrap">Create post</span>
          </button>
        )}
      </div>

      {/* Nav */}
      <nav className="flex-1 flex flex-col gap-1 px-3">
        {NAV_ITEMS.map(({ Icon, label, href }) => {
          const active = pathname === href || (href !== "/" && pathname.startsWith(href));
          const badge  = badges[href] ?? 0;

          const linkEl = (
            <Link
              key={href}
              href={href}
              aria-current={active ? "page" : undefined}
              className={`relative flex items-center w-full rounded-[var(--radius-ui)] transition-colors ${active ? "" : "hover:bg-[var(--bg-hover)]"}`}
              style={{
                height: ROW,
                gap: 12,
                padding: expanded ? "0 10px" : 0,
                justifyContent: expanded ? "flex-start" : "center",
                color:      active ? "var(--text-1)" : "var(--text-4)",
                background: active ? "var(--bg-muted)" : undefined,
              }}
            >
              <span className="relative shrink-0 flex items-center justify-center" style={{ width: 24, height: 24 }}>
                <Icon size={24} />
                <CountBadge count={badge} />
              </span>

              {expanded && (
                <span className="text-sm font-medium flex-1 whitespace-nowrap">{label}</span>
              )}
            </Link>
          );

          return !expanded ? (
            <Tooltip key={href} label={label}>{linkEl}</Tooltip>
          ) : (
            <div key={href}>{linkEl}</div>
          );
        })}
      </nav>

      {/* Divider */}
      <div className="mx-3" style={{ borderTop: "1px solid var(--border)" }} />

      {/* Theme picker — single button + popover */}
      <div className="relative px-3 pt-2 pb-1">
        <Tooltip label="Theme" off={expanded}>
          <button
            onClick={() => setThemeOpen(v => !v)}
            className={`flex items-center w-full rounded-[var(--radius-ui)] transition-colors ${themeOpen ? "" : "hover:bg-[var(--bg-hover)]"}`}
            style={{
              height: ROW,
              gap: 12,
              padding: expanded ? "0 10px" : 0,
              justifyContent: expanded ? "flex-start" : "center",
              color: themeOpen ? "var(--text-1)" : "var(--text-4)",
              background: themeOpen ? "var(--bg-muted)" : undefined,
            }}
          >
            <Palette size={22} strokeWidth={1.75} />
            {expanded && <span className="text-sm font-medium whitespace-nowrap">Theme</span>}
          </button>
        </Tooltip>

        {/* Popover */}
        {themeOpen && (
          <div
            className="absolute z-50 p-2 rounded-xl"
            style={{
              bottom: "calc(100% + 8px)",
              left: expanded ? 12 : "calc(100% + 8px)",
              minWidth: 180,
              background: "var(--bg)",
              border: "1px solid var(--border-card)",
              boxShadow: "0 8px 24px rgba(0,0,0,0.3)",
            }}
          >
            <p className="text-xs font-medium px-2 pt-1 pb-2" style={{ color: "var(--text-5)" }}>
              Theme
            </p>
            {THEMES.map(t => {
              const current = theme === t.id;
              return (
                <button
                  key={t.id}
                  onClick={e => { setTheme(t.id, e); setThemeOpen(false); }}
                  className={`flex items-center gap-2 w-full px-2 h-8 rounded-md text-xs font-medium transition-colors ${current ? "" : "hover:bg-[var(--bg-hover)]"}`}
                  style={{
                    background: current ? "var(--bg-muted)" : undefined,
                    color: current ? "var(--text-1)" : "var(--text-3)",
                  }}
                >
                  <span style={{
                    width: 12, height: 12, borderRadius: "50%", flexShrink: 0,
                    background: t.swatch,
                    boxShadow: current ? "0 0 0 1.5px var(--bg), 0 0 0 3px var(--text-1)" : "inset 0 0 0 1px rgba(255,255,255,0.2)",
                    display: "inline-block",
                  }} />
                  {t.label}
                </button>
              );
            })}
          </div>
        )}
      </div>

      {/* Clerk UserButton */}
      <div className="px-3 pb-4">
        {!expanded ? (
          <Tooltip label="Account">
            <div className="flex justify-center w-full py-2">
              <UserButton />
            </div>
          </Tooltip>
        ) : (
          <div
            className="flex items-center gap-3 rounded-xl px-3 py-2"
            style={{ background: "var(--bg-subtle)", border: "1px solid var(--border)" }}
          >
            <UserButton />
            <div className="flex-1 min-w-0">
              <p className="text-xs font-medium truncate" style={{ color: "var(--text-1)" }}>
                {user?.fullName ?? user?.username ?? "Artist"}
              </p>
              <p className="text-[11px] truncate" style={{ color: "var(--text-5)" }}>
                {user?.primaryEmailAddress?.emailAddress ?? user?.primaryPhoneNumber?.phoneNumber ?? ""}
              </p>
            </div>
          </div>
        )}
      </div>
    </aside>

    {createOpen && <CreatePostModal onClose={() => setCreateOpen(false)} />}
    </>
  );
}
