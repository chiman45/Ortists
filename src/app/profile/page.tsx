"use client";

import BottomNav from "@/components/layout/BottomNav";
import MainHeader from "@/components/layout/MainHeader";
import Sidebar from "@/components/layout/Sidebar";
import ProfileSkeleton from "@/components/ui/skeletons/ProfileSkeleton";
import { type Post as DbPost } from "@/lib/db/posts";
import { type Profile } from "@/lib/db/profiles";
import PostModal from "@/components/ui/PostModal";
import SizePricingEditor from "@/components/profile/SizePricingEditor";
import AddressEditor, { AddressSummary, useMyAddress } from "@/components/address/AddressEditor";
import { shareLink } from "@/lib/shareLink";
import { useUser } from "@clerk/nextjs";
import { Bookmark, Briefcase, Camera, Check, CheckCircle2, Clock, Copy, Eye, Heart, ImageIcon, LayoutGrid, Loader2, MapPin, MoreVertical, Palette, Pause, Pencil, Plus, Share2, SlidersHorizontal, Star, Store, Tag, Trash2, UserCircle, Users, X, Zap } from "lucide-react";
import { galleryListing } from "@/lib/pricing";
import { firstImage } from "@/lib/imageUrl";
const isVideoUrl = (u: string) => /\.(mp4|webm|mov|avi|mkv|ogv)(\?|$)/i.test(u);
import Link from "next/link";
import { useEffect, useRef, useState } from "react";
import { followStyle } from "@/lib/followStyle";
import { invalidate, peek, setCached, swr } from "@/lib/clientCache";

interface FollowUser {
  clerk_id: string;
  display_name: string | null;
  username: string | null;
  avatar_url: string | null;
  tag: string;
}

const TABS = ["Portfolio", "Gallery", "Services", "Saved", "About"] as const;
type Tab = typeof TABS[number];

interface EditForm {
  display_name: string;
  username: string;
  bio: string;
  location: string;
  tag: string;
  available: boolean;
  response_time: string;
  size_prices: Record<string, number>;
}

type EditSection = "Basic Info" | "Portfolio" | "Services" | "Availability" | "Pricing" | "Address" | "Preferences";

function timeAgo(iso: string) {
  const m = Math.floor((Date.now() - new Date(iso).getTime()) / 60000);
  if (m < 1)  return "just now";
  if (m < 60) return `${m}m ago`;
  const h = Math.floor(m / 60);
  if (h < 24) return `${h}h ago`;
  return `${Math.floor(h / 24)}d ago`;
}

export default function ProfilePage() {
  const { user, isLoaded } = useUser();

  const [activeTab, setActiveTab]       = useState<Tab>("Portfolio");
  const [serviceSearch, setServiceSearch] = useState("");
  const [serviceSort, setServiceSort]     = useState<"Popular" | "Latest" | "Price">("Popular");
  const [profile, setProfile]           = useState<Profile | null>(null);
  const [dbPosts, setDbPosts]           = useState<DbPost[]>([]);
  const [savedPosts, setSavedPosts]     = useState<DbPost[]>([]);
  const [recommended, setRecommended]   = useState<Profile[]>([]);
  const [followed, setFollowed]         = useState<Set<string>>(new Set());
  const [liveStats, setLiveStats]       = useState({ followers: 0, following: 0, totalLikes: 0, totalSaves: 0 });
  const [showEdit, setShowEdit]         = useState(false);
  const [saving, setSaving]             = useState(false);
  const [saveError, setSaveError]       = useState<string | null>(null);
  const [shared, setShared]              = useState(false);
  const [avatarPreview, setAvatarPreview]   = useState<string | null>(null);
  const [avatarUploading, setAvatarUploading] = useState(false);
  const avatarInputRef                        = useRef<HTMLInputElement>(null);
  const [bannerPreview, setBannerPreview]   = useState<string | null>(null);
  const [bannerUploading, setBannerUploading] = useState(false);
  const bannerInputRef                        = useRef<HTMLInputElement>(null);
  const [bannerError, setBannerError]       = useState<string | null>(null);
  const [followModal, setFollowModal]   = useState<{ type: "followers" | "following"; users: FollowUser[] } | null>(null);
  const [followLoading, setFollowLoading] = useState(false);
  const [editSection, setEditSection]   = useState<EditSection>("Basic Info");
  // Pickup / delivery address: private, shown only on your own profile
  const myAddress = useMyAddress(!!user);
  const [addressEditing, setAddressEditing] = useState(false);
  const [editForm, setEditForm]         = useState<EditForm>({
    display_name: "", username: "", bio: "", location: "",
    tag: "Artist", available: true, response_time: "Within 24 hours", size_prices: {},
  });
  const [openPostModal, setOpenPostModal] = useState<DbPost | null>(null);
  const [postMenu, setPostMenu]           = useState<string | null>(null);
  const [deleteConfirm, setDeleteConfirm] = useState<string | null>(null);
  const [deleting, setDeleting]           = useState(false);

  // Posts this user has saved. Re-run after the post dialog closes, since
  // saving/unsaving happens inside it.
  function loadSavedPosts() {
    if (!user) return;
    swr<{ posts?: DbPost[] }>(`/api/posts?savedBy=${user.id}`, ({ posts }) => { if (posts) setSavedPosts(posts); });
  }

  useEffect(() => {
    if (!isLoaded || !user) return;

    // Show the profile from the last visit straight away (no skeleton), then refresh it
    const profileKey = `profile:${user.id}`;
    const known = peek<Profile>(profileKey);
    if (known) queueMicrotask(() => setProfile(known));

    // Sync Clerk → Supabase, get profile back
    fetch("/api/profile/sync", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        clerk_id:     user.id,
        display_name: user.fullName ?? user.firstName ?? "Artist",
        username:     user.username ?? user.id.slice(0, 12),
        avatar_url:   user.imageUrl,
      }),
    })
      .then(r => r.json())
      .then(({ profile: p }) => { if (p) { setCached(profileKey, p); setProfile(p); } });

    // Load own posts (API defaults to 12 — would hide older portfolio work)
    swr<{ posts?: DbPost[] }>(`/api/posts?userId=${user.id}&limit=200`, ({ posts }) => { if (posts) setDbPosts(posts); });

    loadSavedPosts();

    // Load recommended artists (other users)
    // Suggestions change rarely: reuse the list for 5 minutes
    swr<{ profiles?: Profile[] }>("/api/profiles", ({ profiles }) => {
      setRecommended((profiles ?? []).filter(p => p.clerk_id !== user.id).slice(0, 4));
    }, 300_000);

    // Load who the user is already following → initialise the followed Set
    swr<{ users?: { clerk_id: string }[] }>(`/api/follows/list?userId=${user.id}&type=following`, ({ users }) => {
      setFollowed(new Set((users ?? []).map(u => u.clerk_id)));
    });

    // Load accurate counts directly from source tables
    swr<{ followers?: number; following?: number; totalLikes?: number; totalSaves?: number }>(`/api/stats?userId=${user.id}`, data => {
      setLiveStats({
        followers:  data.followers  ?? 0,
        following:  data.following  ?? 0,
        totalLikes: data.totalLikes ?? 0,
        totalSaves: data.totalSaves ?? 0,
      });
    });

  }, [user, isLoaded]);

  function openEdit(section: EditSection = "Basic Info") {
    setEditSection(section);
    setEditForm({
      display_name:  profile?.display_name ?? user?.fullName ?? "",
      username:      profile?.username ?? user?.username ?? "",
      bio:           profile?.bio ?? "",
      location:      profile?.location ?? "",
      tag:           profile?.tag ?? "Artist",
      available:     profile?.available ?? true,
      response_time: profile?.response_time ?? "Within 24 hours",
      size_prices:   profile?.size_prices ?? {},
    });
    setAvatarPreview(null);
    setBannerPreview(null);
    setSaveError(null);
    setShowEdit(true);
  }

  async function handleAvatarChange(e: React.ChangeEvent<HTMLInputElement>) {
    const file = e.target.files?.[0];
    if (!file) return;
    e.target.value = "";
    setAvatarUploading(true);
    try {
      const form = new FormData();
      form.append("file", file);
      const res = await fetch("/api/upload", { method: "POST", body: form });
      const { url, error: upErr } = await res.json();
      if (upErr || !url) throw new Error(upErr ?? "Upload failed");
      setAvatarPreview(url);
    } catch (err) {
      setSaveError(err instanceof Error ? err.message : "Avatar upload failed");
    } finally {
      setAvatarUploading(false);
    }
  }

  async function handleBannerChange(e: React.ChangeEvent<HTMLInputElement>) {
    const file = e.target.files?.[0];
    if (!file) return;
    e.target.value = "";
    setBannerError(null);
    setBannerUploading(true);
    try {
      const form = new FormData();
      form.append("file", file);
      const res = await fetch("/api/upload", { method: "POST", body: form });
      const { url, error: upErr } = await res.json();
      if (upErr || !url) throw new Error(upErr ?? "Upload failed");
      if (showEdit) {
        // Inside Edit Profile the new banner is saved with the rest of the form
        setBannerPreview(url);
      } else {
        // Changed straight from the profile header — save it right away
        const saveRes = await fetch("/api/profile/sync", {
          method: "PATCH",
          headers: { "Content-Type": "application/json" },
          body: JSON.stringify({ clerk_id: user?.id, banner_url: url }),
        });
        const data = await saveRes.json();
        if (!saveRes.ok || data.error) throw new Error(data.error ?? "Couldn't save banner");
        if (data.profile) setProfile(data.profile);
      }
    } catch (err) {
      const msg = err instanceof Error ? err.message : "Banner upload failed";
      if (showEdit) setSaveError(msg); else setBannerError(msg);
    } finally {
      setBannerUploading(false);
    }
  }

  async function saveProfile() {
    if (!user) return;
    setSaving(true);
    setSaveError(null);
    try {
      const res = await fetch("/api/profile/sync", {
        method: "PATCH",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          clerk_id:      user.id,
          display_name:  editForm.display_name || null,
          username:      editForm.username || null,
          bio:           editForm.bio || null,
          location:      editForm.location || null,
          tag:           editForm.tag,
          available:     editForm.available,
          response_time: editForm.response_time,
          size_prices:   editForm.size_prices,
          ...(avatarPreview ? { avatar_url: avatarPreview } : {}),
          ...(bannerPreview ? { banner_url: bannerPreview } : {}),
        }),
      });
      const data = await res.json();
      if (data.error) { setSaveError(data.error); return; }
      if (data.profile) setProfile(data.profile);
      setShowEdit(false);
    } catch {
      setSaveError("Network error — please try again.");
    } finally {
      setSaving(false);
    }
  }

  // Same as image sharing: native share sheet on phones, copy link + ✓ elsewhere
  async function handleShareProfile() {
    const nm = profile?.display_name ?? profile?.username ?? "Artist";
    const result = await shareLink({
      url: `${window.location.origin}/u/${profile?.username ?? user?.id}`,
      title: `${nm} on Ortists`,
      text: `Check out ${nm}'s art on Ortists`,
    });
    if (result === "copied") { setShared(true); setTimeout(() => setShared(false), 2000); }
  }

  async function openFollowList(type: "followers" | "following") {
    if (!user) return;
    setFollowLoading(true);
    const res = await fetch(`/api/follows/list?userId=${user.id}&type=${type}`);
    const { users } = await res.json();
    setFollowModal({ type, users: users ?? [] });
    setFollowLoading(false);
  }

  async function toggleFollow(p: Profile) {
    if (!user) return;
    const wasFollowing = followed.has(p.clerk_id);

    // Optimistic update
    const next = new Set(followed);
    if (wasFollowing) next.delete(p.clerk_id); else next.add(p.clerk_id);
    setFollowed(next);
    setLiveStats(s => ({
      ...s,
      following: wasFollowing ? Math.max(0, s.following - 1) : s.following + 1,
    }));

    const res = await fetch("/api/follows", {
      method: wasFollowing ? "DELETE" : "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ followerId: user.id, followingId: p.clerk_id }),
    });

    if (!res.ok) {
      // Revert
      setFollowed(followed);
      setLiveStats(s => ({
        ...s,
        following: wasFollowing ? s.following + 1 : Math.max(0, s.following - 1),
      }));
    }
  }

  async function handleDeletePost(id: string) {
    if (!user) return;
    setDeleting(true);
    const res = await fetch(`/api/posts/${id}?userId=${user.id}`, { method: "DELETE" }).catch(() => null);
    invalidate("/api/posts"); // the feed and this page must not show it again
    if (!res?.ok) {
      setDeleting(false);
      window.alert("Couldn't delete this post — please try again.");
      return;
    }
    setDbPosts(posts => posts.filter(p => p.id !== id));
    setDeleteConfirm(null);
    setDeleting(false);
    setPostMenu(null);
  }

  const name         = profile?.display_name ?? user?.fullName ?? "Your Name";
  const username     = `@${profile?.username ?? user?.username ?? "yourhandle"}`;
  const location     = profile?.location ?? "";
  const tag          = profile?.tag ?? "Artist";
  const bio          = profile?.bio ?? "Tell the world about your art. Click Edit Profile to update.";
  const avatar       = profile?.avatar_url ?? user?.imageUrl ?? "https://i.pravatar.cc/200?img=33";
  const banner       = profile?.banner_url ?? null;
  const followers    = liveStats.followers;
  const following    = liveStats.following;
  const totalLikes   = liveStats.totalLikes;
  const rating       = profile?.rating ?? 0;
  const available    = profile?.available ?? true;
  const responseTime = profile?.response_time ?? "Within 24 hours";

  // Total saves across all posts
  const totalSaves  = dbPosts.reduce((s, p) => s + (p.saves_count ?? 0), 0);

  // Recent activity from real posts
  const recentActivity = dbPosts.slice(0, 3).map(p => ({
    text:  `Uploaded "${p.title}"`,
    time:  timeAgo(p.created_at),
    color: "var(--text-1)",
  }));

  return (
    <div className="flex min-h-screen" style={{ background: "var(--bg)" }}>
      <Sidebar />

      <div className="flex-1 flex flex-col lg:ml-17 min-h-screen min-w-0">
        <MainHeader />

        <main className="flex-1 flex gap-0 pb-24 lg:pb-0">

          {/* Loading skeleton — only while Clerk hasn't resolved yet */}
          {!isLoaded ? (
            <div className="flex-1 min-w-0 px-4 md:px-8 py-6">
              <ProfileSkeleton />
            </div>
          ) : null}

          {/* ── Centre ── */}
          <div className={`flex-1 min-w-0 px-4 md:px-8 py-6${!isLoaded ? " hidden" : ""}`}>

            {/* ── Profile header ── */}
            <div className="mb-6">
              {/* Banner — same crop on phone and desktop, editable in place */}
              <div className="relative h-28 sm:h-40 w-full rounded-2xl overflow-hidden mb-4"
                style={{ background: "var(--buy-bg)", border: "1px solid var(--border)" }}>
                {banner && (
                  // eslint-disable-next-line @next/next/no-img-element
                  <img src={banner} alt="" className="absolute inset-0 w-full h-full object-cover" draggable={false} />
                )}
                {bannerUploading && !showEdit && (
                  <div className="absolute inset-0 flex items-center justify-center" style={{ background: "rgba(0,0,0,0.5)" }}>
                    <Loader2 size={20} className="animate-spin text-[var(--buy-text)]" />
                  </div>
                )}
                <button
                  onClick={() => !bannerUploading && bannerInputRef.current?.click()}
                  disabled={bannerUploading}
                  aria-label="Change banner"
                  className="absolute bottom-2.5 right-2.5 flex items-center gap-1.5 px-2.5 sm:px-3 py-2 rounded-xl text-xs font-medium text-[var(--buy-text)] transition-opacity hover:opacity-85 disabled:opacity-60"
                  style={{ background: "rgba(0,0,0,0.6)", backdropFilter: "blur(10px)", border: "1px solid rgba(255,255,255,0.18)" }}>
                  <Camera size={14} />
                  <span className="hidden sm:inline">{banner ? "Change banner" : "Add banner"}</span>
                </button>
              </div>
              {bannerError && (
                <p className="text-xs mb-3" style={{ color: "var(--danger)" }}>{bannerError}</p>
              )}
              <div className="flex items-start gap-4">
                {/* Avatar — square rounded */}
                <div className="relative shrink-0">
                  {/* eslint-disable-next-line @next/next/no-img-element */}
                  <img src={avatar} alt={name}
                    className="w-20 h-20 sm:w-24 sm:h-24 rounded-2xl object-cover"
                    style={{ border: "2px solid var(--border-card)" }} />
                  {available && (
                    <span className="absolute -bottom-1 -right-1 w-4 h-4 rounded-full border-2"
                      style={{ background: "var(--positive)", borderColor: "var(--bg)" }} />
                  )}
                </div>

                {/* Center info + action buttons stacked */}
                <div className="flex-1 min-w-0">
                  {/* Name row + action buttons on same line for md+ */}
                  <div className="flex items-start justify-between gap-2 mb-1.5">
                    <div className="flex items-center gap-2 min-w-0">
                      <h1 className="text-xl sm:text-2xl font-semibold truncate" style={{ color: "var(--text-1)" }}>{name}</h1>
                      {rating >= 4.0 && <CheckCircle2 size={18} className="shrink-0" style={{ color: "var(--text-1)" }} />}
                    </div>
                    {/* Action buttons — icon-only on xs, text on sm+ */}
                    <div className="flex items-center gap-1.5 shrink-0">
                      <button onClick={handleShareProfile}
                        title={shared ? "Link copied!" : "Share profile"}
                        className="flex items-center gap-1.5 px-2.5 sm:px-4 py-2 rounded-xl text-sm font-medium transition-opacity hover:opacity-70"
                        style={{
                          background: shared ? "rgba(16,185,129,0.12)" : "var(--bg-subtle)",
                          border: `1px solid ${shared ? "rgba(16,185,129,0.3)" : "var(--border)"}`,
                          color: shared ? "var(--positive)" : "var(--text-3)",
                        }}>
                        {shared ? <Check size={15} /> : <Share2 size={15} />}
                        <span className="hidden sm:inline">{shared ? "Copied" : "Share"}</span>
                      </button>
                      <button onClick={() => openEdit("Basic Info")}
                        className="flex items-center gap-1.5 px-2.5 sm:px-4 py-2 rounded-xl text-sm font-semibold transition-opacity hover:opacity-90"
                        style={{ background: "var(--buy-bg)", color: "var(--buy-text)" }}>
                        <Pencil size={14} />
                        <span className="hidden sm:inline">Edit Profile</span>
                      </button>
                    </div>
                  </div>

                  {/* @username · location */}
                  <div className="flex items-center gap-2 mb-2 flex-wrap">
                    <span className="text-sm" style={{ color: "var(--text-4)" }}>{username}</span>
                    {location && (
                      <>
                        <span style={{ color: "var(--text-6)" }}>·</span>
                        <MapPin size={12} style={{ color: "var(--text-5)" }} />
                        <span className="text-sm" style={{ color: "var(--text-4)" }}>{location}</span>
                      </>
                    )}
                  </div>

                  {/* Tag chips */}
                  {tag && (
                    <div className="flex flex-wrap gap-1.5">
                      {tag.split(",").map(t => t.trim()).filter(Boolean).map(t => (
                        <span key={t} className="px-2.5 py-0.5 rounded-full text-xs font-medium"
                          style={{ border: "1px solid var(--border)", color: "var(--text-3)", background: "var(--bg-subtle)" }}>
                          {t}
                        </span>
                      ))}
                    </div>
                  )}
                </div>
              </div>

              {/* Stats bar — below, separated by a divider */}
              <div className="mt-5 pt-4 grid grid-cols-3 sm:flex sm:items-center sm:gap-8 gap-3"
                style={{ borderTop: "1px solid var(--border)" }}>
                {[
                  { value: dbPosts.length,  label: "Portfolio",  onClick: undefined },
                  { value: followers >= 1000 ? `${(followers / 1000).toFixed(1)}K` : followers, label: "Followers",  onClick: () => openFollowList("followers") },
                  { value: following >= 1000 ? `${(following / 1000).toFixed(1)}K` : following, label: "Following",  onClick: () => openFollowList("following") },
                  { value: 0,               label: "Completed",  onClick: undefined },
                  { value: totalLikes >= 1000000 ? `${(totalLikes / 1000000).toFixed(1)}M` : totalLikes >= 1000 ? `${(totalLikes / 1000).toFixed(1)}K` : totalLikes, label: "Likes", onClick: undefined },
                  { value: rating > 0 ? `${rating.toFixed(1)}★` : "—", label: "Rating",    onClick: undefined },
                ].map(({ value, label, onClick }) => (
                  <button key={label} onClick={onClick}
                    className="flex flex-col gap-0.5 text-left transition-opacity"
                    style={{ cursor: onClick ? "pointer" : "default", opacity: 1 }}
                    onMouseEnter={e => { if (onClick) (e.currentTarget as HTMLElement).style.opacity = "0.7"; }}
                    onMouseLeave={e => { (e.currentTarget as HTMLElement).style.opacity = "1"; }}>
                    <p className="text-lg font-semibold leading-none" style={{ color: "var(--text-1)" }}>{value}</p>
                    <p className="text-xs mt-0.5" style={{ color: "var(--text-5)" }}>{label}</p>
                  </button>
                ))}
              </div>
            </div>

            {/* ── Tabs ── */}
            <div className="flex gap-1 mb-5 overflow-x-auto" style={{ scrollbarWidth: "none" }}>
              {([
                { tab: "Portfolio",    icon: LayoutGrid, count: dbPosts.length },
                { tab: "Gallery", icon: Store,       count: 0  },
                { tab: "Services",    icon: Briefcase,   count: 0  },
                { tab: "Saved",       icon: Bookmark,    count: savedPosts.length },
                { tab: "About",       icon: UserCircle,  count: 0  },
              ] as const).map(({ tab, icon: Icon, count }) => (
                <button key={tab} onClick={() => setActiveTab(tab as Tab)}
                  className="shrink-0 flex items-center gap-1.5 px-4 py-2 rounded-xl text-sm font-medium transition"
                  style={{
                    background: activeTab === tab ? "var(--bg-muted)" : "transparent",
                    color:      activeTab === tab ? "var(--text-1)" : "var(--text-4)",
                    border:     activeTab === tab ? "1px solid var(--border-card)" : "1px solid transparent",
                  }}>
                  <Icon size={13} strokeWidth={1.8} />
                  {tab}
                  {count > 0 && (
                    <span className="text-[10px] px-1.5 py-0.5 rounded-full font-semibold"
                      style={{ background: activeTab === tab ? "var(--bg-muted)" : "var(--bg-subtle)", color: activeTab === tab ? "var(--text-1)" : "var(--text-5)" }}>
                      {count}
                    </span>
                  )}
                </button>
              ))}
            </div>

            {/* Portfolio */}
            {activeTab === "Portfolio" && (
              dbPosts.length > 0 ? (
                <div className="columns-2 sm:columns-3 gap-3">
                  {dbPosts.map(post => {
                    const src = firstImage(post.image_url);
                    const isVid = isVideoUrl(src);
                    const menuOpen = postMenu === post.id;
                    // Gallery (for-sale) works carry a price tag; plain feed posts don't
                    const listing = galleryListing(post);
                    return (
                      <div key={post.id}
                        className="block break-inside-avoid mb-3 rounded-xl overflow-hidden group cursor-pointer relative"
                        style={{ background: "var(--bg-subtle)" }}
                        onClick={() => { if (!menuOpen) setOpenPostModal(post); }}>
                        {listing && (
                          <span className="absolute bottom-2 right-2 z-1 flex items-center gap-1 px-2 py-0.5 rounded-full text-[10px] font-semibold text-white pointer-events-none"
                            style={{ background: "var(--bg-muted)", backdropFilter: "blur(6px)" }}>
                            <Tag size={9} /> {listing.price ?? "For sale"}
                          </span>
                        )}
                        {isVid ? (
                          <video src={src} className="w-full object-cover"
                            muted playsInline preload="metadata"
                            onMouseEnter={e => (e.currentTarget as HTMLVideoElement).play()}
                            onMouseLeave={e => { const v = e.currentTarget as HTMLVideoElement; v.pause(); v.currentTime = 0; }} />
                        ) : (
                          // eslint-disable-next-line @next/next/no-img-element
                          <img src={src} alt={post.title}
                            className="w-full h-auto transition-transform duration-300" />
                        )}
                        <div className="absolute inset-0 bg-black/0 group-hover:bg-black/40 transition duration-200 flex flex-col items-start justify-end p-2.5 pointer-events-none">
                          <p className="opacity-0 group-hover:opacity-100 transition-opacity text-[11px] font-medium text-white truncate w-full mb-1">{post.title}</p>
                          <div className="opacity-0 group-hover:opacity-100 transition-opacity flex items-center gap-2">
                            <span className="flex items-center gap-1 text-[11px] text-white"><Heart size={11} /> {post.likes_count}</span>
                            <span className="flex items-center gap-1 text-[11px] text-white"><Bookmark size={11} /> {post.saves_count}</span>
                          </div>
                        </div>
                        {isVid && (
                          <span className="absolute top-2 left-2 px-2 py-0.5 rounded-full text-[10px] font-semibold text-white pointer-events-none"
                            style={{ background: "rgba(0,0,0,0.55)", backdropFilter: "blur(6px)" }}>▶</span>
                        )}
                        {/* Three-dot menu */}
                        <button
                          onClick={e => { e.stopPropagation(); setPostMenu(menuOpen ? null : post.id); }}
                          className="absolute top-2 right-2 w-7 h-7 rounded-full flex items-center justify-center opacity-100 md:opacity-0 md:group-hover:opacity-100 transition-opacity z-10"
                          aria-label="Post options"
                          style={{ background: "rgba(0,0,0,0.65)", backdropFilter: "blur(8px)" }}
                        >
                          <MoreVertical size={13} color="#fff" />
                        </button>
                        {menuOpen && (
                          <div
                            className="absolute top-10 right-2 z-20 rounded-xl overflow-hidden shadow-2xl"
                            style={{ background: "var(--bg-card)", border: "1px solid var(--border)", minWidth: 130 }}
                            onClick={e => e.stopPropagation()}
                          >
                            <button
                              onClick={() => { setPostMenu(null); setDeleteConfirm(post.id); }}
                              className="flex items-center gap-2 w-full px-4 py-2.5 text-sm font-medium transition-colors text-left hover:bg-red-500/10"
                              style={{ color: "var(--danger)" }}
                            >
                              <Trash2 size={14} /> Delete post
                            </button>
                          </div>
                        )}
                      </div>
                    );
                  })}
                </div>
              ) : (
                <div className="flex flex-col items-center py-20 gap-3">
                  <Palette size={32} strokeWidth={1.5} className="mx-auto mb-3" style={{ color: "var(--text-5)" }} />
                  <p className="text-sm font-medium" style={{ color: "var(--text-2)" }}>No posts yet</p>
                  <p className="text-xs" style={{ color: "var(--text-5)" }}>Upload your first artwork to get started</p>
                </div>
              )
            )}


            {/* Saved */}
            {activeTab === "Saved" && (
              savedPosts.length > 0 ? (
                <div className="columns-2 sm:columns-3 gap-3">
                  {savedPosts.map(post => {
                    const src = firstImage(post.image_url);
                    const isVid = isVideoUrl(src);
                    return (
                      <button key={post.id} onClick={() => setOpenPostModal(post)}
                        className="block break-inside-avoid mb-3 rounded-xl overflow-hidden group cursor-pointer relative w-full text-left"
                        style={{ background: "var(--bg-subtle)" }}>
                        {isVid ? (
                          <video src={src} className="w-full object-cover"
                            muted playsInline preload="metadata"
                            onMouseEnter={e => (e.currentTarget as HTMLVideoElement).play()}
                            onMouseLeave={e => { const v = e.currentTarget as HTMLVideoElement; v.pause(); v.currentTime = 0; }} />
                        ) : (
                          // eslint-disable-next-line @next/next/no-img-element
                          <img src={src} alt={post.title}
                            className="w-full h-auto transition-transform duration-300" />
                        )}
                        <div className="absolute inset-0 bg-black/0 group-hover:bg-black/40 transition duration-200 flex flex-col items-start justify-end p-2.5">
                          <p className="opacity-0 group-hover:opacity-100 transition-opacity text-[11px] font-medium text-white truncate w-full mb-1">{post.title}</p>
                          <span className="opacity-0 group-hover:opacity-100 transition-opacity flex items-center gap-1 text-[11px] text-white"><Heart size={11} /> {post.likes_count}</span>
                        </div>
                        {isVid && (
                          <span className="absolute top-2 left-2 px-2 py-0.5 rounded-full text-[10px] font-semibold text-white"
                            style={{ background: "rgba(0,0,0,0.55)", backdropFilter: "blur(6px)" }}>▶</span>
                        )}
                      </button>
                    );
                  })}
                </div>
              ) : (
                <div className="flex flex-col items-center py-20 gap-3">
                  <Bookmark size={32} strokeWidth={1.5} className="mx-auto mb-3" style={{ color: "var(--text-5)" }} />
                  <p className="text-sm font-medium" style={{ color: "var(--text-2)" }}>No saved posts yet</p>
                  <p className="text-xs" style={{ color: "var(--text-5)" }}>Posts you save will appear here</p>
                </div>
              )
            )}

            {/* ── Services tab ── */}
            {activeTab === "Services" && (
              <div className="flex flex-col gap-6">
                {/* Featured service card — only show image posts */}
                {(() => {
                  const featuredPost = dbPosts.find(p => !isVideoUrl(firstImage(p.image_url)));
                  if (!featuredPost) return null;
                  return (
                  <div className="rounded-2xl overflow-hidden flex flex-col sm:flex-row"
                    style={{ background: "var(--bg-card)", border: "1px solid var(--border)", minHeight: 200 }}>
                    <div className="w-full sm:w-2/5 shrink-0 relative" style={{ minHeight: 160 }}>
                      {/* eslint-disable-next-line @next/next/no-img-element */}
                      <img src={firstImage(featuredPost.image_url)} alt={featuredPost.title}
                        className="w-full h-full object-cover" />
                    </div>
                    <div className="flex-1 p-6 flex flex-col">
                      <div className="flex items-center gap-3 mb-3">
                        <span className="text-[11px] font-semibold" style={{ color: "var(--text-1)" }}>Featured</span>
                        <span className="flex items-center gap-1 text-[11px] font-medium"
                          style={{ color: "var(--positive)" }}>
                          <span className="w-1.5 h-1.5 rounded-full inline-block" style={{ background: "var(--positive)" }} />
                          Available
                        </span>
                      </div>
                      <h3 className="text-xl font-semibold mb-2" style={{ color: "var(--text-1)" }}>{featuredPost.title}</h3>
                      <p className="text-sm mb-4 flex-1" style={{ color: "var(--text-4)" }}>
                        {featuredPost.category ?? "Original artwork commission"}
                      </p>
                      {rating > 0 && (
                        <div className="flex items-center gap-2 mb-4">
                          <div className="flex">
                            {Array.from({ length: 5 }).map((_, i) => (
                              <Star key={i} size={14} fill={i < Math.round(rating) ? "#F59E0B" : "none"}
                                style={{ color: "#F59E0B" }} />
                            ))}
                          </div>
                          <span className="text-sm font-semibold" style={{ color: "var(--text-1)" }}>{rating.toFixed(1)}</span>
                          <span className="text-xs" style={{ color: "var(--text-5)" }}>· {dbPosts.length} orders completed</span>
                        </div>
                      )}
                      <div className="flex items-end justify-between mt-auto">
                        <div>
                          <p className="text-xs mb-0.5" style={{ color: "var(--text-5)" }}>Starting at</p>
                          <p className="text-2xl font-semibold" style={{ color: "var(--text-1)" }}>
                            ${Math.round((80 + (rating || 3) * 40) / 10) * 10}
                          </p>
                        </div>
                        <div className="flex items-center gap-4">
                          <div className="flex items-center gap-3 text-xs" style={{ color: "var(--text-5)" }}>
                            <span className="flex items-center gap-1"><Clock size={12} /> 5–7 days</span>
                          </div>
                          <button onClick={() => openEdit("Services")}
                            className="flex items-center gap-2 px-5 py-2.5 rounded-full text-sm font-semibold text-[var(--buy-text)] transition-opacity hover:opacity-90"
                            style={{ background: "var(--buy-bg)" }}>
                            Request Service →
                          </button>
                        </div>
                      </div>
                    </div>
                  </div>
                  );
                })()}

                {/* Search + sort + grid */}
                <div>
                  <div className="flex items-center gap-3 mb-5">
                    <div className="flex-1 flex items-center gap-2.5 px-4 py-2.5 rounded-2xl"
                      style={{ background: "var(--bg-subtle)", border: "1px solid var(--border)" }}>
                      <Eye size={14} style={{ color: "var(--text-5)" }} />
                      <input
                        type="text"
                        value={serviceSearch}
                        onChange={e => setServiceSearch(e.target.value)}
                        placeholder="Search services..."
                        className="flex-1 bg-transparent outline-none text-sm"
                        style={{ color: "var(--text-1)" }}
                      />
                    </div>
                    <div className="flex items-center gap-1 text-sm font-medium" style={{ color: "var(--text-5)" }}>
                      <span>Sort:</span>
                      {(["Popular", "Latest", "Price"] as const).map(s => (
                        <button key={s} onClick={() => setServiceSort(s)} className="px-3 py-1.5 rounded-lg transition"
                          style={{
                            background: serviceSort === s ? "var(--bg-subtle)" : "transparent",
                            color: serviceSort === s ? "var(--text-1)" : "var(--text-5)",
                            fontWeight: serviceSort === s ? 700 : 400,
                            border: serviceSort === s ? "1px solid var(--border)" : "none",
                          }}>
                          {s}
                        </button>
                      ))}
                    </div>
                  </div>

                  {(() => {
                    const q = serviceSearch.toLowerCase();
                    let filtered = dbPosts.filter(p => {
                      const src = firstImage(p.image_url);
                      if (isVideoUrl(src)) return false;
                      if (!q) return true;
                      return p.title?.toLowerCase().includes(q) || p.category?.toLowerCase().includes(q);
                    });
                    if (serviceSort === "Latest") filtered = [...filtered].sort((a, b) => new Date(b.created_at ?? 0).getTime() - new Date(a.created_at ?? 0).getTime());
                    else if (serviceSort === "Price") filtered = [...filtered].sort((a, b) => (b.likes_count ?? 0) - (a.likes_count ?? 0));
                    else filtered = [...filtered].sort((a, b) => (b.likes_count ?? 0) - (a.likes_count ?? 0));
                    return filtered.length > 0 ? (
                    <div className="grid grid-cols-1 sm:grid-cols-2 gap-4">
                      {filtered.map((post, idx) => {
                        const src = firstImage(post.image_url);
                        if (isVideoUrl(src)) return null;
                        const price = Math.round((80 + (rating || 3) * 40 + idx * 30) / 10) * 10;
                        return (
                          <div key={post.id} className="rounded-2xl overflow-hidden"
                            style={{ background: "var(--bg-card)", border: "1px solid var(--border)" }}>
                            <div className="relative" style={{ height: 200 }}>
                              {/* eslint-disable-next-line @next/next/no-img-element */}
                              <img src={src} alt={post.title} className="w-full h-full object-cover" />
                              <span className="absolute top-3 left-3 px-3 py-1 rounded-full text-xs font-semibold"
                                style={{ background: "#F59E0B", color: "#000" }}>
                                From ₹{price}
                              </span>
                            </div>
                            <div className="p-4">
                              <div className="flex items-center justify-between mb-1">
                                <h4 className="font-semibold text-sm" style={{ color: "var(--text-1)" }}>{post.title}</h4>
                                <span className="text-[11px] font-medium flex items-center gap-1"
                                  style={{ color: available ? "var(--positive)" : "var(--danger)" }}>
                                  <span className="w-1.5 h-1.5 rounded-full inline-block"
                                    style={{ background: available ? "var(--positive)" : "var(--danger)" }} />
                                  {available ? "Available" : "Fully Booked"}
                                </span>
                              </div>
                              <p className="text-xs mb-3" style={{ color: "var(--text-5)" }}>
                                {post.category ?? "Original artwork"}
                              </p>
                              <div className="flex items-center gap-4 text-xs" style={{ color: "var(--text-5)" }}>
                                <span className="flex items-center gap-1"><Clock size={11} /> 5–7d</span>
                                <span className="flex items-center gap-1"><Copy size={11} /> 2×</span>
                                {rating > 0 && (
                                  <span className="flex items-center gap-1">
                                    <Star size={11} fill="#F59E0B" style={{ color: "#F59E0B" }} />
                                    {rating.toFixed(1)} ({post.likes_count})
                                  </span>
                                )}
                                <span className="ml-auto" style={{ color: "var(--text-4)" }}>→</span>
                              </div>
                            </div>
                          </div>
                        );
                      })}
                    </div>
                  ) : (
                    <div className="flex flex-col items-center py-16 gap-4">
                      <div className="w-16 h-16 rounded-2xl flex items-center justify-center"
                        style={{ background: "var(--bg-muted)", border: "1px solid var(--border-card)" }}>
                        <Briefcase size={24} style={{ color: "var(--text-1)" }} />
                      </div>
                      <div className="text-center">
                        <p className="font-medium mb-1" style={{ color: "var(--text-2)" }}>No services yet</p>
                        <p className="text-sm" style={{ color: "var(--text-5)" }}>Add your first service to start getting hired</p>
                      </div>
                      <button onClick={() => openEdit("Services")}
                        className="flex items-center gap-2 px-5 py-2.5 rounded-xl text-sm font-semibold text-[var(--buy-text)]"
                        style={{ background: "var(--buy-bg)" }}>
                        <Plus size={15} /> Add Service
                      </button>
                    </div>
                  );
                  })()}
                </div>
              </div>
            )}

            {activeTab === "Gallery" && (() => {
              const galleryPosts = dbPosts.filter(p => {
                if (!p.description) return false;
                try { const j = JSON.parse(p.description); return j._price !== undefined; }
                catch { return false; }
              });
              return galleryPosts.length > 0 ? (
                <div className="columns-2 sm:columns-3 gap-3">
                  {galleryPosts.map(post => {
                    let price: string | null = null;
                    try { price = JSON.parse(post.description ?? "")._price ?? null; } catch { /* */ }
                    const src = firstImage(post.image_url);
                    const isVid = isVideoUrl(src);
                    const menuOpen = postMenu === post.id;
                    return (
                      <div key={post.id}
                        className="block break-inside-avoid mb-3 rounded-xl overflow-hidden group cursor-pointer relative"
                        style={{ background: "var(--bg-subtle)" }}
                        onClick={() => { if (!menuOpen) setOpenPostModal(post); }}>
                        {isVid ? (
                          <video src={src} className="w-full object-cover" muted playsInline preload="metadata" />
                        ) : (
                          // eslint-disable-next-line @next/next/no-img-element
                          <img src={src} alt={post.title} className="w-full h-auto transition-transform duration-300" />
                        )}
                        <div className="absolute inset-0 bg-black/0 group-hover:bg-black/50 transition duration-200 flex flex-col items-start justify-end p-2.5 pointer-events-none">
                          <p className="opacity-0 group-hover:opacity-100 transition-opacity text-[11px] font-medium text-white truncate w-full mb-0.5">{post.title}</p>
                          {price && (
                            <span className="opacity-0 group-hover:opacity-100 transition-opacity text-[11px] font-semibold" style={{ color: "var(--text-1)" }}>{price}</span>
                          )}
                        </div>
                        {price && (
                          <span className="absolute top-2 left-2 px-2 py-0.5 rounded-full text-[10px] font-semibold pointer-events-none"
                            style={{ background: "var(--bg-muted)", color: "var(--text-1)", backdropFilter: "blur(6px)" }}>
                            {price}
                          </span>
                        )}
                        {/* Three-dot menu */}
                        <button
                          onClick={e => { e.stopPropagation(); setPostMenu(menuOpen ? null : post.id); }}
                          className="absolute top-2 right-2 w-7 h-7 rounded-full flex items-center justify-center opacity-100 md:opacity-0 md:group-hover:opacity-100 transition-opacity z-10"
                          aria-label="Post options"
                          style={{ background: "rgba(0,0,0,0.65)", backdropFilter: "blur(8px)" }}
                        >
                          <MoreVertical size={13} color="#fff" />
                        </button>
                        {menuOpen && (
                          <div
                            className="absolute top-10 right-2 z-20 rounded-xl overflow-hidden shadow-2xl"
                            style={{ background: "var(--bg-card)", border: "1px solid var(--border)", minWidth: 130 }}
                            onClick={e => e.stopPropagation()}
                          >
                            <button
                              onClick={() => { setPostMenu(null); setDeleteConfirm(post.id); }}
                              className="flex items-center gap-2 w-full px-4 py-2.5 text-sm font-medium transition-colors text-left hover:bg-red-500/10"
                              style={{ color: "var(--danger)" }}
                            >
                              <Trash2 size={14} /> Delete post
                            </button>
                          </div>
                        )}
                      </div>
                    );
                  })}
                </div>
              ) : (
                <div className="flex flex-col items-center py-20 gap-3">
                  <ImageIcon size={32} strokeWidth={1.5} className="mx-auto mb-3" style={{ color: "var(--text-5)" }} />
                  <p className="text-sm font-medium" style={{ color: "var(--text-2)" }}>No gallery posts yet</p>
                  <p className="text-xs" style={{ color: "var(--text-5)" }}>Posts with a price appear here automatically</p>
                </div>
              );
            })()}

            {activeTab === "About" && (
              <div className="rounded-2xl p-5 flex flex-col gap-4"
                style={{ background: "var(--bg-card)", border: "1px solid var(--border)" }}>
                {[
                  { label: "Display Name", value: name },
                  { label: "Username",     value: username },
                  { label: "Location",     value: location || "Not set" },
                  { label: "Tag / Role",   value: tag },
                  { label: "Response Time",value: responseTime },
                  { label: "Availability", value: available ? "Available for new projects" : "Currently busy" },
                ].map(({ label, value }) => (
                  <div key={label} className="flex justify-between items-center py-2"
                    style={{ borderBottom: "1px solid var(--border)" }}>
                    <span className="text-xs font-medium" style={{ color: "var(--text-5)" }}>{label}</span>
                    <span className="text-sm" style={{ color: "var(--text-2)" }}>{value}</span>
                  </div>
                ))}
                {bio && (
                  <div>
                    <p className="text-xs font-medium mb-1" style={{ color: "var(--text-5)" }}>Bio</p>
                    <p className="text-sm leading-relaxed" style={{ color: "var(--text-3)" }}>{bio}</p>
                  </div>
                )}
                {/* Address: private, used for courier pickup and delivery */}
                <div className="pt-1">
                  <div className="flex items-center justify-between mb-2">
                    <p className="text-xs font-medium" style={{ color: "var(--text-5)" }}>Address</p>
                    <button onClick={() => { setAddressEditing(!myAddress.address); openEdit("Address"); }}
                      className="text-xs font-medium transition-opacity hover:opacity-80" style={{ color: "var(--text-1)" }}>
                      {myAddress.address ? "Edit" : "Add address"}
                    </button>
                  </div>
                  {myAddress.address
                    ? <AddressSummary address={myAddress.address} />
                    : <p className="text-sm" style={{ color: "var(--text-4)" }}>
                        {myAddress.loaded ? "No address added yet. You need one to sell artwork." : "Loading…"}
                      </p>}
                </div>
              </div>
            )}
          </div>

          {/* ── Right sidebar ── */}
          <div className="hidden xl:flex flex-col gap-4 w-72 shrink-0 px-4 py-6"
            style={{ borderLeft: "1px solid var(--border)", position: "sticky", top: 72, alignSelf: "flex-start", maxHeight: "calc(100vh - 88px)", overflowY: "auto", scrollbarWidth: "none" }}>

            {/* Availability */}
            <div className="rounded-2xl p-4" style={{ background: "var(--bg-card)", border: "1px solid var(--border)" }}>
              <div className="flex items-center gap-2 mb-3">
                <span className="w-2 h-2 rounded-full"
                  style={{ background: available ? "var(--positive)" : "#9CA3AF" }} />
                <p className="text-sm font-medium" style={{ color: "var(--text-1)" }}>Availability Status</p>
              </div>
              <p className="text-xs mb-3" style={{ color: "var(--text-4)" }}>
                {available ? "Available for new projects" : "Currently busy"}
              </p>
              {[
                { label: "Response time:", value: responseTime },
                { label: "Posts:",         value: dbPosts.length.toString() },
              ].map(({ label, value }) => (
                <div key={label} className="flex justify-between text-xs mb-1.5">
                  <span style={{ color: "var(--text-5)" }}>{label}</span>
                  <span className="font-medium" style={{ color: "var(--text-2)" }}>{value}</span>
                </div>
              ))}
            </div>

            {/* Recommended Artists */}
            <div className="rounded-2xl p-4" style={{ background: "var(--bg-card)", border: "1px solid var(--border)" }}>
              <div className="flex items-center gap-2 mb-3">
                <Users size={14} style={{ color: "var(--text-1)" }} />
                <p className="text-sm font-medium" style={{ color: "var(--text-1)" }}>Recommended Artists</p>
              </div>
              {recommended.length === 0 ? (
                <p className="text-xs" style={{ color: "var(--text-5)" }}>No other artists yet</p>
              ) : (
                <div className="flex flex-col gap-3">
                  {recommended.map(p => (
                    <div key={p.clerk_id} className="flex items-center gap-2.5">
                      {/* eslint-disable-next-line @next/next/no-img-element */}
                      <img
                        src={p.avatar_url ?? `https://i.pravatar.cc/80?u=${p.clerk_id}`}
                        alt={p.display_name ?? "Artist"}
                        className="w-8 h-8 rounded-full object-cover shrink-0" />
                      <div className="flex-1 min-w-0">
                        <Link href={`/u/${(p.username || p.clerk_id).replace(/^@+/, "")}`}>
                          <p className="text-xs font-medium truncate hover:underline"
                            style={{ color: "var(--text-1)" }}>
                            {p.display_name ?? p.username}
                          </p>
                        </Link>
                        <p className="text-[10px]" style={{ color: "var(--text-5)" }}>{p.tag}</p>
                      </div>
                      <button
                        onClick={() => toggleFollow(p)}
                        className="text-[10px] font-medium px-2.5 py-1 rounded-full shrink-0 transition hover:opacity-80"
                        style={followStyle(followed.has(p.clerk_id))}>
                        {followed.has(p.clerk_id) ? "Following" : "Follow"}
                      </button>
                    </div>
                  ))}
                </div>
              )}
            </div>
          </div>
        </main>
      </div>

      <BottomNav />

      {/* One banner picker shared by the profile header and Edit Profile */}
      <input ref={bannerInputRef} type="file" accept="image/*" className="hidden" onChange={handleBannerChange} />

      {/* ── Followers / Following Modal ── */}
      {(followModal || followLoading) && (
        <div
          className="fixed inset-0 z-50 flex items-center justify-center p-4"
          style={{ background: "rgba(0,0,0,0.65)", backdropFilter: "blur(6px)" }}
          onClick={e => e.target === e.currentTarget && setFollowModal(null)}
        >
          <div className="w-full max-w-sm rounded-2xl overflow-hidden"
            style={{ background: "var(--bg-card)", border: "1px solid var(--border)", boxShadow: "0 8px 40px rgba(0,0,0,0.5)" }}>
            <div className="flex items-center gap-3 px-5 py-4" style={{ borderBottom: "1px solid var(--border)" }}>
              <h3 className="text-sm font-semibold flex-1 capitalize" style={{ color: "var(--text-1)" }}>
                {followModal?.type ?? "Loading…"}
              </h3>
              <button onClick={() => setFollowModal(null)} style={{ color: "var(--text-5)" }}>
                <X size={16} />
              </button>
            </div>

            <div className="overflow-y-auto" style={{ maxHeight: 420, scrollbarWidth: "none" }}>
              {followLoading && (
                <div className="flex justify-center py-10">
                  <div className="w-6 h-6 rounded-full border-2 animate-spin"
                    style={{ borderColor: "var(--bg-subtle)", borderTopColor: "var(--text-3)" }} />
                </div>
              )}

              {!followLoading && followModal?.users.length === 0 && (
                <p className="text-sm text-center py-10" style={{ color: "var(--text-5)" }}>
                  No {followModal.type} yet
                </p>
              )}

              {!followLoading && followModal?.users.map(u => (
                <Link
                  key={u.clerk_id}
                  href={`/u/${(u.username || u.clerk_id).replace(/^@+/, "")}`}
                  onClick={() => setFollowModal(null)}
                  className="flex items-center gap-3 px-5 py-3 transition-colors"
                  style={{ borderBottom: "1px solid var(--border)" }}
                  onMouseEnter={e => ((e.currentTarget as HTMLElement).style.background = "var(--bg-hover)")}
                  onMouseLeave={e => ((e.currentTarget as HTMLElement).style.background = "transparent")}
                >
                  {/* eslint-disable-next-line @next/next/no-img-element */}
                  <img
                    src={u.avatar_url ?? `https://i.pravatar.cc/80?u=${u.clerk_id}`}
                    alt={u.display_name ?? "User"}
                    className="w-10 h-10 rounded-full object-cover shrink-0"
                    style={{ border: "2px solid var(--border-card)" }}
                  />
                  <div className="flex-1 min-w-0">
                    <p className="text-sm font-medium truncate" style={{ color: "var(--text-1)" }}>
                      {u.display_name ?? u.username}
                    </p>
                    <p className="text-xs" style={{ color: "var(--text-5)" }}>
                      @{u.username} · {u.tag}
                    </p>
                  </div>
                  <span className="text-xs font-medium shrink-0" style={{ color: "var(--text-1)" }}>View →</span>
                </Link>
              ))}
            </div>
          </div>
        </div>
      )}

      {/* ── Edit Profile Modal — sidebar layout ── */}
      {showEdit && (
        <div className="fixed inset-0 z-50 flex items-center justify-center p-0 md:p-4"
          style={{ background: "rgba(0,0,0,0.7)", backdropFilter: "blur(8px)" }}
          onClick={e => e.target === e.currentTarget && setShowEdit(false)}>
          {/* Phones: full-screen sheet with section tabs on top. md+: sidebar dialog. */}
          <div className="w-full flex flex-col md:flex-row overflow-hidden md:rounded-2xl h-dvh md:h-145 md:max-w-215"
            style={{ background: "var(--bg)", border: "1px solid var(--border)", boxShadow: "0 24px 80px rgba(0,0,0,0.6)" }}>

            {/* ── Phone top bar ── */}
            <div className="md:hidden flex items-center justify-between px-4 py-3 shrink-0 order-1"
              style={{ borderBottom: "1px solid var(--border)", paddingTop: "max(0.75rem, env(safe-area-inset-top))" }}>
              <div className="min-w-0">
                <p className="text-base font-semibold" style={{ color: "var(--text-1)" }}>Edit Profile</p>
                <p className="text-xs truncate" style={{ color: "var(--text-5)" }}>{name}</p>
              </div>
              <button onClick={() => { setShowEdit(false); setSaveError(null); }} aria-label="Close"
                className="w-9 h-9 flex items-center justify-center rounded-full transition-opacity hover:opacity-70"
                style={{ color: "var(--text-4)", background: "var(--bg-subtle)" }}>
                <X size={18} />
              </button>
            </div>

            {/* ── Left sidebar (top tab strip on phones) ── */}
            <div className="w-full md:w-52 shrink-0 flex flex-col order-2 md:order-1 border-b md:border-b-0 md:border-r"
              style={{ background: "var(--bg-subtle)", borderColor: "var(--border)" }}>
              {/* Header */}
              <div className="hidden md:block px-5 py-5" style={{ borderBottom: "1px solid var(--border)" }}>
                <p className="text-sm font-semibold mb-0.5" style={{ color: "var(--text-1)" }}>Edit Profile</p>
                <p className="text-xs truncate" style={{ color: "var(--text-5)" }}>{name}</p>
              </div>

              {/* Nav */}
              <nav className="flex flex-row md:flex-col gap-1 md:gap-0.5 p-2 md:p-3 md:flex-1 overflow-x-auto" style={{ scrollbarWidth: "none" }}>
                {([
                  { key: "Basic Info",   icon: UserCircle  },
                  { key: "Portfolio",    icon: LayoutGrid  },
                  { key: "Services",     icon: Briefcase   },
                  { key: "Availability", icon: Clock       },
                  { key: "Pricing",      icon: Store       },
                  { key: "Address",      icon: MapPin      },
                  { key: "Preferences",  icon: SlidersHorizontal },
                ] as { key: EditSection; icon: React.ElementType }[]).map(({ key, icon: Icon }) => (
                  <button key={key} onClick={() => setEditSection(key)}
                    className="flex items-center gap-2 md:gap-2.5 px-3 py-2 md:py-2.5 rounded-xl text-sm font-medium transition text-left shrink-0 whitespace-nowrap md:w-full"
                    style={{
                      background: editSection === key ? "var(--bg-muted)" : "transparent",
                      color:      editSection === key ? "var(--text-1)" : "var(--text-4)",
                    }}>
                    <Icon size={15} strokeWidth={1.8} />
                    {key}
                  </button>
                ))}
              </nav>
            </div>

            {/* ── Right content panel ── */}
            <div className="flex-1 flex flex-col min-w-0 min-h-0 order-3 md:order-2">
              {/* Panel header (desktop) */}
              <div className="hidden md:flex items-center justify-between px-6 py-4 shrink-0"
                style={{ borderBottom: "1px solid var(--border)" }}>
                <h2 className="text-base font-semibold" style={{ color: "var(--text-1)" }}>{editSection}</h2>
                <button onClick={() => setShowEdit(false)}
                  className="transition-opacity hover:opacity-70" style={{ color: "var(--text-5)" }}>
                  <X size={18} />
                </button>
              </div>

              {/* Scrollable body */}
              <div className="flex-1 overflow-y-auto px-4 md:px-6 py-5" style={{ scrollbarWidth: "none" }}>

                {/* ── Basic Info ── */}
                {editSection === "Basic Info" && (
                  <div className="flex flex-col gap-5">
                    {/* Banner */}
                    <div>
                      <p className="text-xs font-medium mb-3" style={{ color: "var(--text-5)" }}>Banner</p>
                      <div className="relative h-24 sm:h-28 w-full rounded-xl overflow-hidden cursor-pointer"
                        style={{ background: "var(--buy-bg)", border: "1px solid var(--border)" }}
                        onClick={() => !bannerUploading && bannerInputRef.current?.click()}>
                        {(bannerPreview ?? banner) && (
                          // eslint-disable-next-line @next/next/no-img-element
                          <img src={(bannerPreview ?? banner)!} alt="banner" className="absolute inset-0 w-full h-full object-cover" />
                        )}
                        <div className="absolute inset-0 flex items-center justify-center gap-1.5 text-xs font-medium text-[var(--buy-text)]"
                          style={{ background: "rgba(0,0,0,0.35)" }}>
                          {bannerUploading
                            ? <Loader2 size={16} className="animate-spin" />
                            : <><Camera size={14} /> {(bannerPreview ?? banner) ? "Change banner" : "Upload banner"}</>}
                        </div>
                      </div>
                      <p className="text-[11px] mt-1.5" style={{ color: "var(--text-5)" }}>Wide image works best. JPG, PNG or WEBP.</p>
                    </div>

                    {/* Profile photo row */}
                    <div>
                      <p className="text-xs font-medium mb-3" style={{ color: "var(--text-5)" }}>Profile Photo</p>
                      <div className="flex items-center gap-4">
                        <div className="relative cursor-pointer shrink-0"
                          onClick={() => !avatarUploading && avatarInputRef.current?.click()}>
                          {/* eslint-disable-next-line @next/next/no-img-element */}
                          <img src={avatarPreview ?? avatar} alt="avatar"
                            className="w-16 h-16 rounded-xl object-cover"
                            style={{ border: "2px solid var(--border-card)" }} />
                          {avatarUploading && (
                            <div className="absolute inset-0 rounded-xl flex items-center justify-center"
                              style={{ background: "rgba(0,0,0,0.5)" }}>
                              <Loader2 size={16} className="animate-spin text-white" />
                            </div>
                          )}
                        </div>
                        <div>
                          <button onClick={() => !avatarUploading && avatarInputRef.current?.click()}
                            className="flex items-center gap-1.5 px-4 py-2 rounded-xl text-xs font-medium transition-opacity hover:opacity-80 mb-1.5"
                            style={{ background: "var(--bg-subtle)", border: "1px solid var(--border)", color: "var(--text-2)" }}>
                            <Camera size={13} /> Upload Photo
                          </button>
                          <p className="text-[11px]" style={{ color: "var(--text-5)" }}>JPG, PNG or WEBP. Max 5 MB.</p>
                        </div>
                        <input ref={avatarInputRef} type="file" accept="image/*" className="hidden" onChange={handleAvatarChange} />
                      </div>
                    </div>

                    {/* Full Name + Username */}
                    <div className="grid grid-cols-1 sm:grid-cols-2 gap-4">
                      <div>
                        <label className="text-xs font-medium mb-1.5 block" style={{ color: "var(--text-5)" }}>Full Name</label>
                        <input value={editForm.display_name}
                          onChange={e => setEditForm(f => ({ ...f, display_name: e.target.value }))}
                          placeholder="Your full name"
                          className="w-full px-3 py-2.5 rounded-xl text-sm outline-none"
                          style={{ background: "var(--bg-subtle)", border: "1px solid var(--border)", color: "var(--text-1)" }} />
                      </div>
                      <div>
                        <label className="text-xs font-medium mb-1.5 block" style={{ color: "var(--text-5)" }}>Username</label>
                        <input value={editForm.username}
                          onChange={e => setEditForm(f => ({ ...f, username: e.target.value }))}
                          placeholder="@yourhandle"
                          className="w-full px-3 py-2.5 rounded-xl text-sm outline-none"
                          style={{ background: "var(--bg-subtle)", border: "1px solid var(--border)", color: "var(--text-1)" }} />
                      </div>
                    </div>

                    {/* Bio */}
                    <div>
                      <div className="flex items-center justify-between mb-1.5">
                        <label className="text-xs font-medium" style={{ color: "var(--text-5)" }}>Bio</label>
                        <button className="flex items-center gap-1 text-[11px] font-medium transition-opacity hover:opacity-80"
                          style={{ color: "var(--text-1)" }}>
                          <Zap size={11} /> Improve with AI
                        </button>
                      </div>
                      <textarea value={editForm.bio}
                        onChange={e => setEditForm(f => ({ ...f, bio: e.target.value.slice(0, 400) }))}
                        placeholder="Tell the world about your art..."
                        rows={4}
                        className="w-full px-3 py-2.5 rounded-xl text-sm outline-none resize-none"
                        style={{ background: "var(--bg-subtle)", border: "1px solid var(--border)", color: "var(--text-1)" }} />
                      <p className="text-[11px] text-right mt-1" style={{ color: "var(--text-5)" }}>
                        {editForm.bio.length} / 400
                      </p>
                    </div>

                    {/* Location */}
                    <div>
                      <label className="text-xs font-medium mb-1.5 block" style={{ color: "var(--text-5)" }}>Location</label>
                      <input value={editForm.location}
                        onChange={e => setEditForm(f => ({ ...f, location: e.target.value }))}
                        placeholder="City, Country"
                        className="w-full px-3 py-2.5 rounded-xl text-sm outline-none"
                        style={{ background: "var(--bg-subtle)", border: "1px solid var(--border)", color: "var(--text-1)" }} />
                    </div>

                    {saveError && (
                      <p className="text-xs text-center" style={{ color: "var(--danger)" }}>{saveError}</p>
                    )}
                  </div>
                )}

                {/* ── Services ── */}
                {editSection === "Services" && (
                  <div className="flex flex-col gap-4">
                    <div className="flex items-center justify-between">
                      <p className="text-xs" style={{ color: "var(--text-5)" }}>
                        {dbPosts.length > 0 ? `${dbPosts.length} active · 0 paused` : "No services yet"}
                      </p>
                      <button className="flex items-center gap-1.5 px-4 py-2 rounded-xl text-xs font-semibold text-[var(--buy-text)]"
                        style={{ background: "var(--buy-bg)" }}>
                        <Plus size={13} /> Add Service
                      </button>
                    </div>
                    {dbPosts.length > 0 ? (
                      <div className="rounded-xl overflow-hidden" style={{ border: "1px solid var(--border)" }}>
                        {dbPosts.map((post, i) => (
                          <div key={post.id} className="flex items-center gap-3 px-4 py-3"
                            style={{ borderBottom: i < dbPosts.length - 1 ? "1px solid var(--border)" : "none" }}>
                            <div className="flex-1 min-w-0">
                              <p className="text-sm font-semibold truncate" style={{ color: "var(--text-1)" }}>{post.title}</p>
                              <div className="flex items-center gap-2 mt-0.5">
                                {rating > 0 && (
                                  <span className="flex items-center gap-1 text-[11px]" style={{ color: "#F59E0B" }}>
                                    <Star size={10} fill="currentColor" /> {rating.toFixed(1)}
                                  </span>
                                )}
                                <span className="text-[11px]" style={{ color: "var(--text-5)" }}>
                                  {post.likes_count} orders · From ${Math.round((80 + (rating || 3) * 40) / 10) * 10}
                                </span>
                              </div>
                            </div>
                            <div className="flex items-center gap-1 shrink-0">
                              {[
                                { icon: Pencil, label: "Edit" },
                                { icon: Copy,   label: "Duplicate" },
                                { icon: Pause,  label: "Pause" },
                                { icon: Trash2, label: "" },
                              ].map(({ icon: Icon, label }) => (
                                <button key={label || "del"}
                                  className="flex items-center gap-1 px-2 py-1.5 rounded-lg text-xs transition-opacity hover:opacity-70"
                                  style={{ color: label === "" ? "var(--danger)" : "var(--text-4)" }}>
                                  <Icon size={13} />
                                  {label && <span className="hidden sm:inline">{label}</span>}
                                </button>
                              ))}
                            </div>
                          </div>
                        ))}
                      </div>
                    ) : (
                      <div className="flex flex-col items-center py-12 gap-3">
                        <Briefcase size={32} style={{ color: "var(--text-6)" }} />
                        <p className="text-sm" style={{ color: "var(--text-5)" }}>No services yet. Add one to start getting hired.</p>
                      </div>
                    )}
                  </div>
                )}

                {/* ── Availability ── */}
                {editSection === "Availability" && (
                  <div className="flex flex-col gap-5">
                    <div className="flex items-center justify-between p-4 rounded-xl"
                      style={{ background: "var(--bg-subtle)", border: "1px solid var(--border)" }}>
                      <div>
                        <p className="text-sm font-medium" style={{ color: "var(--text-1)" }}>Available for projects</p>
                        <p className="text-xs mt-0.5" style={{ color: "var(--text-5)" }}>Show as available to potential clients</p>
                      </div>
                      <button onClick={() => setEditForm(f => ({ ...f, available: !f.available }))}
                        className="w-11 h-6 rounded-full flex items-center px-0.5 transition shrink-0"
                        style={{ background: editForm.available ? "var(--buy-bg)" : "var(--bg-muted)" }}>
                        <span className="w-5 h-5 rounded-full bg-white shadow transition-transform"
                          style={{ transform: editForm.available ? "translateX(20px)" : "translateX(0)" }} />
                      </button>
                    </div>
                    <div>
                      <label className="text-xs font-medium mb-1.5 block" style={{ color: "var(--text-5)" }}>Response Time</label>
                      <input value={editForm.response_time}
                        onChange={e => setEditForm(f => ({ ...f, response_time: e.target.value }))}
                        placeholder="e.g. Within 24 hours"
                        className="w-full px-3 py-2.5 rounded-xl text-sm outline-none"
                        style={{ background: "var(--bg-subtle)", border: "1px solid var(--border)", color: "var(--text-1)" }} />
                    </div>
                    <div>
                      <label className="text-xs font-medium mb-1.5 block" style={{ color: "var(--text-5)" }}>Tag / Role</label>
                      <input value={editForm.tag}
                        onChange={e => setEditForm(f => ({ ...f, tag: e.target.value }))}
                        placeholder="e.g. Artist, Illustrator, UI/UX Designer"
                        className="w-full px-3 py-2.5 rounded-xl text-sm outline-none"
                        style={{ background: "var(--bg-subtle)", border: "1px solid var(--border)", color: "var(--text-1)" }} />
                      <p className="text-[11px] mt-1" style={{ color: "var(--text-5)" }}>Comma-separated for multiple tags</p>
                    </div>
                  </div>
                )}

                {/* ── Pricing: artist sets a price per canvas size ── */}
                {editSection === "Pricing" && (
                  <SizePricingEditor
                    value={editForm.size_prices}
                    onChange={next => setEditForm(f => ({ ...f, size_prices: next }))}
                  />
                )}

                {/* ── Address: saved on its own, separately from "Save Changes" ── */}
                {editSection === "Address" && (
                  <div className="flex flex-col gap-4">
                    <p className="text-xs leading-relaxed" style={{ color: "var(--text-4)" }}>
                      The courier collects sold artworks from this address, and your own orders are delivered here.
                    </p>
                    {myAddress.address && !addressEditing ? (
                      <div className="rounded-xl p-4 flex flex-col gap-3" style={{ background: "var(--bg-card)", border: "1px solid var(--border)" }}>
                        <AddressSummary address={myAddress.address} />
                        <button onClick={() => setAddressEditing(true)}
                          className="self-start px-4 py-2 rounded-xl text-sm font-medium transition-opacity hover:opacity-80"
                          style={{ background: "var(--bg-muted)", color: "var(--text-1)", border: "1px solid var(--border-card)" }}>
                          Edit address
                        </button>
                      </div>
                    ) : (
                      <AddressEditor
                        key={myAddress.address?.id ?? "new"}
                        initial={myAddress.address}
                        defaultName={name}
                        onSaved={a => { myAddress.setAddress(a); setAddressEditing(false); }}
                        onCancel={myAddress.address ? () => setAddressEditing(false) : undefined}
                      />
                    )}
                  </div>
                )}

                {/* ── Other sections placeholder ── */}
                {(editSection === "Portfolio" || editSection === "Preferences") && (
                  <div className="flex flex-col items-center justify-center py-16 gap-3">
                    <div className="w-14 h-14 rounded-2xl flex items-center justify-center"
                      style={{ background: "var(--bg-muted)", border: "1px solid var(--border-card)" }}>
                      <SlidersHorizontal size={22} style={{ color: "var(--text-1)" }} />
                    </div>
                    <p className="text-sm font-medium" style={{ color: "var(--text-2)" }}>{editSection} settings</p>
                    <p className="text-xs" style={{ color: "var(--text-5)" }}>Coming soon</p>
                  </div>
                )}
              </div>

              {/* Footer */}
              <div className="px-4 md:px-6 py-3 md:py-4 flex items-center justify-between gap-3 shrink-0"
                style={{ borderTop: "1px solid var(--border)", paddingBottom: "max(0.75rem, env(safe-area-inset-bottom))" }}>
                <button onClick={() => { setShowEdit(false); setSaveError(null); }}
                  className="text-sm font-medium transition-opacity hover:opacity-70"
                  style={{ color: "var(--text-4)" }}>
                  Cancel
                </button>
                {/* The address has its own Save button above */}
                {editSection !== "Address" && (
                <button onClick={saveProfile} disabled={saving || avatarUploading}
                  className="flex items-center gap-2 px-6 py-2.5 rounded-xl text-sm font-semibold text-[var(--buy-text)] transition-opacity hover:opacity-90 disabled:opacity-50"
                  style={{ background: "var(--buy-bg)" }}>
                  {saving ? "Saving…" : <><Check size={14} /> Save Changes</>}
                </button>
                )}
              </div>
            </div>
          </div>
        </div>
      )}
      {openPostModal && (
        <PostModal
          post={openPostModal}
          isOwner={true}
          ownerId={user?.id}
          currentUserId={user?.id}
          onClose={() => { setOpenPostModal(null); invalidate("/api/posts"); loadSavedPosts(); }}
          onUpdate={updated => setDbPosts(posts => posts.map(p => p.id === updated.id ? updated : p))}
        />
      )}

      {/* Click-outside to close post menu */}
      {postMenu && (
        <div className="fixed inset-0 z-10" onClick={() => setPostMenu(null)} />
      )}

      {/* Delete confirmation modal */}
      {deleteConfirm && (
        <div
          className="fixed inset-0 z-50 flex items-center justify-center p-4"
          style={{ background: "rgba(0,0,0,0.65)", backdropFilter: "blur(6px)" }}
          onClick={e => e.target === e.currentTarget && setDeleteConfirm(null)}
        >
          <div
            className="w-full max-w-sm rounded-2xl p-6 flex flex-col gap-4"
            style={{ background: "var(--bg-card)", border: "1px solid var(--border)", boxShadow: "0 24px 60px rgba(0,0,0,0.5)" }}
          >
            <div className="flex items-center gap-3">
              <div className="w-10 h-10 rounded-full flex items-center justify-center shrink-0"
                style={{ background: "rgba(239,68,68,0.15)", border: "1px solid rgba(239,68,68,0.3)" }}>
                <Trash2 size={18} style={{ color: "var(--danger)" }} />
              </div>
              <div>
                <p className="font-semibold text-sm" style={{ color: "var(--text-1)" }}>Delete post?</p>
                <p className="text-xs mt-0.5" style={{ color: "var(--text-5)" }}>This action cannot be undone.</p>
              </div>
            </div>
            <div className="flex gap-3">
              <button
                onClick={() => setDeleteConfirm(null)}
                disabled={deleting}
                className="flex-1 py-2.5 rounded-xl text-sm font-medium transition-opacity hover:opacity-70 disabled:opacity-50"
                style={{ background: "var(--bg-subtle)", border: "1px solid var(--border)", color: "var(--text-3)" }}
              >
                Cancel
              </button>
              <button
                onClick={() => handleDeletePost(deleteConfirm)}
                disabled={deleting}
                className="flex-1 py-2.5 rounded-xl text-sm font-semibold flex items-center justify-center gap-2 transition-opacity hover:opacity-90 disabled:opacity-50"
                style={{ background: "var(--danger)", color: "var(--text-1)" }}
              >
                {deleting ? <><Loader2 size={14} className="animate-spin" /> Deleting…</> : "Delete"}
              </button>
            </div>
          </div>
        </div>
      )}
    </div>
  );
}
