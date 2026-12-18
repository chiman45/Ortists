"use client";

import { useNotifications } from "@/hooks/useNotifications";
import CreatePostModal from "@/components/create/CreatePostModal";
import { CreateIcon, FeedIcon, GalleryIcon, HiringIcon, ProfileIcon } from "@/components/ui/NavIcons";
import Link from "next/link";
import { usePathname } from "next/navigation";
import { useState } from "react";

type NavItem = { Icon: React.ComponentType<{ size?: number }>; label: string; href: string };

const LEFT_NAV: NavItem[] = [
  { Icon: FeedIcon,    label: "Feed",    href: "/feed"    },
  { Icon: GalleryIcon, label: "Gallery", href: "/gallery" },
];

const RIGHT_NAV: NavItem[] = [
  { Icon: HiringIcon,  label: "Hiring",  href: "/hiring"  },
  { Icon: ProfileIcon, label: "Profile", href: "/profile" },
];

function Badge({ count }: { count: number }) {
  if (!count) return null;
  return (
    <span
      className="absolute -top-1 -right-2 flex items-center justify-center rounded-full text-[10px] font-medium tabular-nums text-white"
      style={{ minWidth: 16, height: 16, padding: "0 4px", background: "#E5484D", boxShadow: "0 0 0 2px var(--bg-nav)" }}
    >
      {count > 99 ? "99+" : count}
    </span>
  );
}

export default function BottomNav() {
  const pathname = usePathname();
  const { unreadMessages, newLikes } = useNotifications();
  // Same Portfolio / Gallery create flow the desktop sidebar opens
  const [createOpen, setCreateOpen] = useState(false);

  const badges: Record<string, number> = {
    "/feed":   newLikes,
    "/hiring": unreadMessages,
  };

  function isActive(href: string) {
    return pathname === href || (href !== "/" && pathname.startsWith(href));
  }

  function renderItem({ Icon, label, href }: NavItem) {
    const active = isActive(href);
    return (
      <Link
        key={href}
        href={href}
        aria-current={active ? "page" : undefined}
        className="relative flex-1 min-w-0 flex flex-col items-center gap-1 py-1 transition-colors"
        style={{ color: active ? "var(--text-1)" : "var(--text-4)" }}
      >
        <span className="relative">
          <Icon size={24} />
          <Badge count={badges[href] ?? 0} />
        </span>
        <span className="text-[11px] font-medium">{label}</span>
      </Link>
    );
  }

  return (
    <>
    <nav
      className="lg:hidden fixed bottom-0 left-0 right-0 z-50 flex items-center justify-between px-2 pt-2"
      style={{
        paddingBottom: "max(8px, env(safe-area-inset-bottom))",
        background: "var(--bg-nav)",
        backdropFilter: "blur(28px)",
        WebkitBackdropFilter: "blur(28px)",
        borderTop: "1px solid var(--border)",
      }}
    >
      {LEFT_NAV.map(renderItem)}

      {/* Centre create button — opens the Portfolio / Gallery chooser */}
      <button
        type="button"
        onClick={() => setCreateOpen(true)}
        aria-label="Create post"
        className="shrink-0 mx-2 flex items-center justify-center w-12 h-12 rounded-[var(--radius-card)] transition-transform active:scale-95"
        style={{ background: "var(--buy-bg)", color: "var(--buy-text)" }}
      >
        <CreateIcon size={24} />
      </button>

      {RIGHT_NAV.map(renderItem)}
    </nav>

    {createOpen && <CreatePostModal onClose={() => setCreateOpen(false)} />}
    </>
  );
}
