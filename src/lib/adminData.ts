// Server-only: everything the admin console reads and changes.
// Every function here assumes the caller has already passed requireAdmin().
import { clerkClient } from "@clerk/nextjs/server";
import { adminDb } from "@/utils/supabase/admin";
import { galleryListing } from "@/lib/pricing";
import { firstImage } from "@/lib/imageUrl";
import { shipPaidOrders } from "@/lib/shipping";
import { PAID_STATUSES, artistSharePaise, revenueByArtist, type Payout, type RevenueOrder } from "@/lib/revenue";
import { logAdminAction, type AdminIdentity } from "@/lib/admin";
import { deleteAccount, removePost as removeSharedPost, removeUserContent } from "@/lib/accountDeletion";

export const PAGE_SIZE = 25;

export class AdminError extends Error {
  constructor(message: string, public status = 400) { super(message); }
}

/** Search text made safe for a PostgREST `or(...ilike...)` filter. */
function likeTerm(q: string | null): string | null {
  const t = (q ?? "").trim().replace(/[,()%_\\*]/g, " ").replace(/\s+/g, " ").slice(0, 80);
  return t ? `%${t}%` : null;
}

const range = (page: number) => {
  const p = Math.max(0, page);
  return [p * PAGE_SIZE, p * PAGE_SIZE + PAGE_SIZE - 1] as const;
};

async function count(table: string, apply?: (q: ReturnType<typeof base>) => ReturnType<typeof base>) {
  let q = base(table);
  if (apply) q = apply(q);
  const { count: n } = await q;
  return n ?? 0;
}
function base(table: string) {
  return adminDb.from(table).select("*", { count: "exact", head: true });
}

// ── Overview ────────────────────────────────────────────────────────────────

export const OVERVIEW_DAYS = [7, 30, 90];

const DAY_MS = 864e5;
/** Calendar day in India (YYYY-MM-DD): the team reads the charts in IST. */
const istDay = (ms: number) => new Date(ms + 5.5 * 36e5).toISOString().slice(0, 10);

/** created_at (and amount) of every row since a date, 1000 at a time (Supabase's page limit). */
async function rowsSince(table: string, sinceIso: string): Promise<{ created_at: string; amount_paise?: number | null }[]> {
  const out: { created_at: string; amount_paise?: number | null }[] = [];
  for (let from = 0; from < 50_000; from += 1000) {
    let q = adminDb.from(table).select(table === "orders" ? "created_at, amount_paise" : "created_at").gte("created_at", sinceIso);
    if (table === "orders") q = q.in("status", PAID_STATUSES);
    const { data, error } = await q.order("created_at").order("id").range(from, from + 999);
    if (error) throw new AdminError(error.message, 500);
    const rows = (data ?? []) as unknown as { created_at: string; amount_paise?: number | null }[];
    out.push(...rows);
    if (rows.length < 1000) break;
  }
  return out;
}

/** Daily totals for the last `days` days (today included), and the same totals for the period before. */
async function trends(days: number) {
  const today = istDay(Date.now());
  const todayStart = new Date(`${today}T00:00:00+05:30`).getTime();
  const start = todayStart - (days - 1) * DAY_MS;
  const sinceIso = new Date(start - days * DAY_MS).toISOString();

  const zero = () => ({ users: 0, posts: 0, orders: 0, revenuePaise: 0, hires: 0, messages: 0 });
  const byDay = new Map<string, ReturnType<typeof zero>>();
  for (let i = 0; i < days; i++) byDay.set(istDay(start + i * DAY_MS), zero());
  const previous = zero();

  const [users, posts, orders, hires, messages] = await Promise.all(
    ["profiles", "posts", "orders", "hire_requests", "messages"].map(t => rowsSince(t, sinceIso)),
  );
  const add = (key: "users" | "posts" | "orders" | "hires" | "messages", rows: typeof users) => {
    for (const r of rows) {
      const at = new Date(r.created_at).getTime();
      const bucket = at < start ? previous : byDay.get(istDay(at));
      if (!bucket) continue;
      bucket[key] += 1;
      if (key === "orders") bucket.revenuePaise += r.amount_paise ?? 0;
    }
  };
  add("users", users); add("posts", posts); add("orders", orders); add("hires", hires); add("messages", messages);

  return { days, daily: [...byDay].map(([date, v]) => ({ date, ...v })), previous };
}

export async function overview(days = 30) {
  const now = Date.now();
  const weekAgo = new Date(now - 7 * 864e5).toISOString();
  const dayAgo = new Date(now - 864e5).toISOString();
  const nowIso = new Date(now).toISOString();

  const [
    users, newUsers, artists, clients,
    posts, postsWeek, galleryPosts, comments, commentsDay, stories,
    hiresPending, hiresAccepted, hiresCompleted, hiresDeclined,
    ordersPaid, ordersProcessing, ordersShipped, ordersDelivered, ordersPending,
    conversations, messagesDay,
  ] = await Promise.all([
    count("profiles"),
    count("profiles", q => q.gte("created_at", weekAgo)),
    count("profiles", q => q.eq("role", "artist")),
    count("profiles", q => q.eq("role", "client")),
    count("posts"),
    count("posts", q => q.gte("created_at", weekAgo)),
    count("posts", q => q.like("category", "gallery:%")),
    count("comments"),
    count("comments", q => q.gte("created_at", dayAgo)),
    count("stories", q => q.gt("expires_at", nowIso)),
    count("hire_requests", q => q.eq("status", "pending")),
    count("hire_requests", q => q.eq("status", "accepted")),
    count("hire_requests", q => q.eq("status", "completed")),
    count("hire_requests", q => q.eq("status", "declined")),
    count("orders", q => q.eq("status", "paid")),
    count("orders", q => q.eq("status", "processing")),
    count("orders", q => q.eq("status", "shipped")),
    count("orders", q => q.eq("status", "delivered")),
    count("orders", q => q.eq("status", "pending")),
    count("conversations"),
    count("messages", q => q.gte("created_at", dayAgo)),
  ]);

  // Money actually received (orders past payment)
  const { data: paidRows } = await adminDb.from("orders")
    .select("amount_paise").in("status", PAID_STATUSES).limit(10000);
  const revenuePaise = (paidRows ?? []).reduce((s, r) => s + (r.amount_paise ?? 0), 0);

  const [trend, activity] = await Promise.all([
    trends(OVERVIEW_DAYS.includes(days) ? days : 30), recentActivity(),
  ]);

  return {
    trend,
    users: { total: users, newThisWeek: newUsers, artists, clients },
    content: { posts, postsThisWeek: postsWeek, galleryListings: galleryPosts, comments, commentsToday: commentsDay, activeStories: stories },
    hires: { pending: hiresPending, accepted: hiresAccepted, completed: hiresCompleted, declined: hiresDeclined },
    orders: {
      awaitingShipment: ordersPaid, processing: ordersProcessing, shipped: ordersShipped,
      delivered: ordersDelivered, unpaid: ordersPending, revenuePaise,
    },
    messaging: { conversations, messagesToday: messagesDay },
    activity,
  };
}

export interface ActivityItem {
  kind: "signup" | "post" | "comment" | "order" | "hire" | "story";
  id: string; at: string; who: string; text: string; link: string | null; image: string | null;
}

async function recentActivity(): Promise<ActivityItem[]> {
  const n = 12;
  const [p, po, c, o, h, s] = await Promise.all([
    adminDb.from("profiles").select("clerk_id, username, display_name, avatar_url, role, created_at").order("created_at", { ascending: false }).limit(n),
    adminDb.from("posts").select("id, title, author_name, image_url, category, created_at").order("created_at", { ascending: false }).limit(n),
    adminDb.from("comments").select("id, post_id, author_name, text, created_at").order("created_at", { ascending: false }).limit(n),
    adminDb.from("orders").select("id, item_title, item_image, amount_paise, status, shipping_name, created_at").order("created_at", { ascending: false }).limit(n),
    adminDb.from("hire_requests").select("id, project_title, client_name, artist_name, status, created_at").order("created_at", { ascending: false }).limit(n),
    adminDb.from("stories").select("id, author_name, image_url, created_at").order("created_at", { ascending: false }).limit(n),
  ]);
  const items: ActivityItem[] = [
    ...(p.data ?? []).map(r => ({
      kind: "signup" as const, id: r.clerk_id, at: r.created_at, who: r.display_name || r.username || "New user",
      text: `joined${r.role ? ` as ${r.role === "artist" ? "an artist" : "a client"}` : ""}`,
      link: r.username ? `/u/${encodeURIComponent(r.username.trim())}` : null, image: r.avatar_url,
    })),
    ...(po.data ?? []).map(r => ({
      kind: "post" as const, id: r.id, at: r.created_at, who: r.author_name,
      text: `${(r.category ?? "").startsWith("gallery:") ? "listed for sale" : "posted"} “${r.title}”`,
      link: `/feed/${r.id}`, image: firstImage(r.image_url) ?? null,
    })),
    ...(c.data ?? []).map(r => ({
      kind: "comment" as const, id: r.id, at: r.created_at, who: r.author_name,
      text: `commented: “${String(r.text).slice(0, 90)}”`, link: `/feed/${r.post_id}`, image: null,
    })),
    ...(o.data ?? []).map(r => ({
      kind: "order" as const, id: r.id, at: r.created_at, who: r.shipping_name || "A buyer",
      text: `ordered “${r.item_title ?? "Artwork"}” · ₹${Math.round((r.amount_paise ?? 0) / 100).toLocaleString("en-IN")} · ${r.status}`,
      link: null, image: r.item_image,
    })),
    ...(h.data ?? []).map(r => ({
      kind: "hire" as const, id: r.id, at: r.created_at, who: r.client_name || "A client",
      text: `sent a hire request “${r.project_title}” to ${r.artist_name} · ${r.status}`,
      link: `/hiring/projects/${r.id}`, image: null,
    })),
    ...(s.data ?? []).map(r => ({
      kind: "story" as const, id: r.id, at: r.created_at, who: r.author_name,
      text: "added a story", link: null, image: r.image_url,
    })),
  ];
  return items.filter(i => i.at).sort((a, b) => b.at.localeCompare(a.at)).slice(0, 40);
}

// ── Lists ───────────────────────────────────────────────────────────────────

export async function listUsers(q: string | null, page: number) {
  let query = adminDb.from("profiles")
    .select("clerk_id, username, display_name, avatar_url, role, phone, location, followers_count, created_at", { count: "exact" })
    .order("created_at", { ascending: false });
  const term = likeTerm(q);
  if (term) query = query.or(`username.ilike.${term},display_name.ilike.${term},phone.ilike.${term},clerk_id.ilike.${term}`);
  const [from, to] = range(page);
  const { data, count: total, error } = await query.range(from, to);
  if (error) throw new AdminError(error.message, 500);

  const rows = data ?? [];
  const ids = rows.map(r => r.clerk_id);

  // Sign-in details from Clerk (email, banned, last active) + post counts
  const clerk = new Map<string, { email: string | null; banned: boolean; lastActiveAt: number | null }>();
  if (ids.length) {
    try {
      const { data: users } = await (await clerkClient()).users.getUserList({ userId: ids, limit: 100 });
      for (const u of users) {
        clerk.set(u.id, {
          email: u.primaryEmailAddress?.emailAddress ?? u.emailAddresses[0]?.emailAddress ?? null,
          banned: u.banned, lastActiveAt: u.lastActiveAt,
        });
      }
    } catch (e) {
      console.error("[admin] Clerk user list failed:", e instanceof Error ? e.message : e);
    }
  }
  const postCounts = new Map<string, number>();
  if (ids.length) {
    const { data: ps } = await adminDb.from("posts").select("user_id").in("user_id", ids).limit(5000);
    for (const p of ps ?? []) postCounts.set(p.user_id, (postCounts.get(p.user_id) ?? 0) + 1);
  }

  return {
    total: total ?? 0, page, pageSize: PAGE_SIZE,
    rows: rows.map(r => ({
      ...r,
      email: clerk.get(r.clerk_id)?.email ?? null,
      banned: clerk.get(r.clerk_id)?.banned ?? false,
      inClerk: clerk.has(r.clerk_id),
      lastActiveAt: clerk.get(r.clerk_id)?.lastActiveAt ?? null,
      posts: postCounts.get(r.clerk_id) ?? 0,
    })),
  };
}

export async function listPosts(q: string | null, page: number, kind: string | null) {
  let query = adminDb.from("posts")
    .select("id, user_id, author_name, author_username, title, description, image_url, category, likes_count, comments_count, saves_count, created_at", { count: "exact" })
    .order("created_at", { ascending: false });
  const term = likeTerm(q);
  if (term) query = query.or(`title.ilike.${term},author_name.ilike.${term},author_username.ilike.${term}`);
  if (kind === "gallery") query = query.like("category", "gallery:%");
  else if (kind === "feed") query = query.not("category", "like", "gallery:%");
  const [from, to] = range(page);
  const { data, count: total, error } = await query.range(from, to);
  if (error) throw new AdminError(error.message, 500);
  return {
    total: total ?? 0, page, pageSize: PAGE_SIZE,
    rows: (data ?? []).map(p => {
      const listing = galleryListing(p);
      return {
        id: p.id, user_id: p.user_id, author_name: p.author_name, author_username: p.author_username,
        title: p.title, image: firstImage(p.image_url) ?? null, category: p.category,
        forSale: !!listing, price: listing?.price ?? null,
        likes: p.likes_count ?? 0, comments: p.comments_count ?? 0, saves: p.saves_count ?? 0,
        created_at: p.created_at,
      };
    }),
  };
}

export async function listComments(q: string | null, page: number) {
  let query = adminDb.from("comments")
    .select("id, user_id, author_name, author_avatar, post_id, text, created_at", { count: "exact" })
    .order("created_at", { ascending: false });
  const term = likeTerm(q);
  if (term) query = query.or(`text.ilike.${term},author_name.ilike.${term}`);
  const [from, to] = range(page);
  const { data, count: total, error } = await query.range(from, to);
  if (error) throw new AdminError(error.message, 500);
  const postIds = [...new Set((data ?? []).map(c => c.post_id))];
  const titles = new Map<string, string>();
  if (postIds.length) {
    const { data: ps } = await adminDb.from("posts").select("id, title").in("id", postIds);
    for (const p of ps ?? []) titles.set(p.id, p.title);
  }
  return {
    total: total ?? 0, page, pageSize: PAGE_SIZE,
    rows: (data ?? []).map(c => ({ ...c, post_title: titles.get(c.post_id) ?? null })),
  };
}

export async function listStories(page: number) {
  const [from, to] = range(page);
  const { data, count: total, error } = await adminDb.from("stories")
    .select("id, user_id, author_name, author_username, image_url, created_at, expires_at", { count: "exact" })
    .order("created_at", { ascending: false }).range(from, to);
  if (error) throw new AdminError(error.message, 500);
  const now = new Date().toISOString();
  return {
    total: total ?? 0, page, pageSize: PAGE_SIZE,
    rows: (data ?? []).map(s => ({ ...s, active: !!s.expires_at && s.expires_at > now })),
  };
}

export async function listHires(q: string | null, page: number, status: string | null) {
  let query = adminDb.from("hire_requests")
    .select("id, project_title, client_id, client_name, artist_clerk_id, artist_name, budget, currency, deadline, status, created_at, updated_at", { count: "exact" })
    .order("created_at", { ascending: false });
  const term = likeTerm(q);
  if (term) query = query.or(`project_title.ilike.${term},client_name.ilike.${term},artist_name.ilike.${term}`);
  if (status && HIRE_STATUSES.includes(status)) query = query.eq("status", status);
  const [from, to] = range(page);
  const { data, count: total, error } = await query.range(from, to);
  if (error) throw new AdminError(error.message, 500);
  return { total: total ?? 0, page, pageSize: PAGE_SIZE, rows: data ?? [] };
}

export async function listOrders(q: string | null, page: number, status: string | null) {
  let query = adminDb.from("orders")
    .select("id, razorpay_order_id, razorpay_payment_id, buyer_clerk_id, seller_clerk_id, post_id, item_title, item_image, item_paise, shipping_paise, amount_paise, status, shipping_name, shipping_phone, shipping_city, shipping_state, shipping_pincode, shiprocket_order_id, shiprocket_shipment_id, awb_code, courier_name, tracking_url, created_at", { count: "exact" })
    .order("created_at", { ascending: false });
  const term = likeTerm(q);
  if (term) query = query.or(`item_title.ilike.${term},shipping_name.ilike.${term},razorpay_order_id.ilike.${term},razorpay_payment_id.ilike.${term},awb_code.ilike.${term}`);
  if (status && ORDER_STATUSES.includes(status)) query = query.eq("status", status);
  const [from, to] = range(page);
  const { data, count: total, error } = await query.range(from, to);
  if (error) throw new AdminError(error.message, 500);
  return { total: total ?? 0, page, pageSize: PAGE_SIZE, rows: data ?? [] };
}

export async function listLog(page: number) {
  const [from, to] = range(page);
  const { data, count: total, error } = await adminDb.from("admin_actions")
    .select("*", { count: "exact" }).order("created_at", { ascending: false }).range(from, to);
  if (error) {
    // Table not created yet (migration 022 not run)
    return { total: 0, page, pageSize: PAGE_SIZE, rows: [], missing: true };
  }
  return { total: total ?? 0, page, pageSize: PAGE_SIZE, rows: data ?? [], missing: false };
}

// ── Activity log ────────────────────────────────────────────────────────────

/** Where each kind of activity is stored, and which column says who did it. */
const ACTIVITY_SOURCES = [
  { kind: "signup",  table: "profiles",        person: "clerk_id",       key: "id",           cols: "role" },
  { kind: "post",    table: "posts",           person: "user_id",        key: "id",           cols: "title, category" },
  { kind: "comment", table: "comments",        person: "user_id",        key: "id",           cols: "post_id, text" },
  { kind: "like",    table: "likes",           person: "user_id",        key: "post_id",      cols: "post_id" },
  { kind: "save",    table: "saves",           person: "user_id",        key: "post_id",      cols: "post_id" },
  { kind: "follow",  table: "follows",         person: "follower_id",    key: "following_id", cols: "following_id" },
  { kind: "rating",  table: "artwork_ratings", person: "user_id",        key: "id",           cols: "artwork_id, rating" },
  { kind: "story",   table: "stories",         person: "user_id",        key: "id",           cols: "image_url" },
  { kind: "order",   table: "orders",          person: "buyer_clerk_id", key: "id",           cols: "post_id, item_title, amount_paise, status, shipping_name" },
  { kind: "hire",    table: "hire_requests",   person: "client_id",      key: "id",           cols: "project_title, artist_name, status, client_name" },
  { kind: "admin",   table: "admin_actions",   person: "admin_id",       key: "id",           cols: "admin_name, summary, action" },
] as const;

type ActivitySource = (typeof ACTIVITY_SOURCES)[number];
type RawActivity = Record<string, string | number | null> & { created_at: string };

/** The newest `needed` rows of one source, and how many match in total. */
async function newestFrom(src: ActivitySource, needed: number, people: string[] | null, since: string | null) {
  const rows: RawActivity[] = [];
  let total = 0;
  const cols = [...new Set(["created_at", src.person, src.key, ...src.cols.split(", ")])].join(", ");
  while (rows.length < needed) {
    let q = adminDb.from(src.table).select(cols, { count: "exact" }).not("created_at", "is", null);
    if (people) q = q.in(src.person, people);
    if (since) q = q.gte("created_at", since);
    const size = Math.min(1000, needed - rows.length);
    const { data, count: n, error } = await q
      .order("created_at", { ascending: false }).order(src.key).order(src.person)
      .range(rows.length, rows.length + size - 1);
    if (error) {
      // The admin log table is optional until migration 022 has been run
      if (src.kind === "admin") return { rows: [], total: 0 };
      throw new AdminError(error.message, 500);
    }
    total = n ?? 0;
    rows.push(...((data ?? []) as unknown as RawActivity[]));
    if (rows.length >= total || !data?.length) break;
  }
  return { rows, total };
}

const ACTIVITY_PERIODS: Record<string, number> = { day: 1, week: 7, month: 30 };

/** Everything people did on the site, newest first, merged from the tables that record it. */
export async function listActivity(q: string | null, page: number, kind: string | null, period: string | null) {
  const empty = { total: 0, page, pageSize: PAGE_SIZE, rows: [] };
  const periodDays = ACTIVITY_PERIODS[period ?? ""];
  const since = periodDays ? new Date(Date.now() - periodDays * DAY_MS).toISOString() : null;

  // Search is by person: turn the name into user ids first
  let people: string[] | null = null;
  const term = likeTerm(q);
  if (term) {
    const { data, error } = await adminDb.from("profiles").select("clerk_id")
      .or(`username.ilike.${term},display_name.ilike.${term}`).limit(100);
    if (error) throw new AdminError(error.message, 500);
    people = (data ?? []).map(p => p.clerk_id);
    if (!people.length) return empty;
  }

  const sources = ACTIVITY_SOURCES.filter(s => !kind || s.kind === kind);
  const needed = (page + 1) * PAGE_SIZE;
  const found = await Promise.all(sources.map(s => newestFrom(s, needed, people, since)));
  const items = found
    .flatMap((f, i) => f.rows.map(row => ({ src: sources[i], row, at: new Date(row.created_at).getTime() })))
    .sort((a, b) => b.at - a.at)
    .slice(page * PAGE_SIZE, needed);

  // Names and titles for the rows on this page only
  const userIds = [...new Set(items.flatMap(({ src, row }) => [row[src.person], row.following_id]).filter(Boolean))] as string[];
  const postIds = [...new Set(items.flatMap(({ row }) => [row.post_id, row.artwork_id]).filter(Boolean))] as string[];
  const [profiles, posts] = await Promise.all([
    userIds.length ? adminDb.from("profiles").select("clerk_id, username, display_name, avatar_url").in("clerk_id", userIds) : null,
    postIds.length ? adminDb.from("posts").select("id, title").in("id", postIds) : null,
  ]);
  const byId = new Map((profiles?.data ?? []).map(p => [p.clerk_id as string, p]));
  const titles = new Map((posts?.data ?? []).map(p => [p.id as string, p.title as string]));
  const nameOf = (id: unknown) => { const p = byId.get(String(id)); return p?.display_name || p?.username || null; };
  const profileLink = (id: unknown) => { const u = byId.get(String(id))?.username?.trim(); return u ? `/u/${encodeURIComponent(u)}` : null; };

  return {
    total: found.reduce((n, f) => n + f.total, 0), page, pageSize: PAGE_SIZE,
    rows: items.map(({ src, row }) => {
      const personId = row[src.person];
      const postId = row.post_id ?? row.artwork_id;
      const post = postId ? { target: titles.get(String(postId)) ?? "a removed post", link: titles.has(String(postId)) ? `/feed/${postId}` : null } : { target: null, link: null };
      const what: { text: string; target: string | null; link: string | null; detail: string | null } = (() => {
        switch (src.kind) {
          case "signup":  return { text: "Joined Ortists", target: null, link: null, detail: row.role ? String(row.role) : null };
          case "post":    return { text: String(row.category ?? "").startsWith("gallery:") ? "Listed for sale" : "Posted", target: String(row.title || "Untitled"), link: `/feed/${row.id}`, detail: null };
          case "comment": return { text: "Commented on", ...post, detail: String(row.text ?? "").slice(0, 200) };
          case "like":    return { text: "Liked", ...post, detail: null };
          case "save":    return { text: "Saved", ...post, detail: null };
          case "follow":  return { text: "Followed", target: nameOf(row.following_id) ?? "a removed user", link: profileLink(row.following_id), detail: null };
          case "rating":  return { text: "Rated", ...post, detail: `${row.rating} out of 5` };
          case "story":   return { text: "Added a story", target: null, link: null, detail: null };
          case "order": {
            const text = row.status === "pending" ? "Started checkout for" : row.status === "failed" ? "Payment failed for" : "Bought";
            return { text, target: String(row.item_title ?? "Artwork"), link: post.link, detail: `₹${Math.round(Number(row.amount_paise ?? 0) / 100).toLocaleString("en-IN")}` };
          }
          case "hire":    return { text: `Sent ${row.artist_name ?? "an artist"} a hire request for`, target: String(row.project_title ?? "Project"), link: `/hiring/projects/${row.id}`, detail: row.status ? String(row.status) : null };
          case "admin":   return { text: String(row.summary ?? row.action ?? "Admin action"), target: null, link: null, detail: null };
        }
      })();
      return {
        id: `${src.kind}-${personId}-${row[src.key]}`, kind: src.kind, at: row.created_at,
        who: nameOf(personId) ?? String(row.client_name ?? row.shipping_name ?? row.admin_name ?? "Removed user"),
        username: byId.get(String(personId))?.username?.trim() || null,
        avatar: byId.get(String(personId))?.avatar_url ?? null,
        ...what,
      };
    }),
  };
}

// ── Revenue and artist payouts ──────────────────────────────────────────────

const PAYOUTS_MISSING = "Run supabase/migrations/023_artist_payouts.sql in the Supabase SQL editor first.";
/** Postgres / PostgREST codes for "this table doesn't exist". */
const isMissingTable = (code: string | undefined) => code === "42P01" || code === "PGRST205";

/** Every row of a query, 1000 at a time (Supabase's page limit). */
async function allRows<T>(get: (from: number, to: number) => PromiseLike<{ data: unknown; error: { message: string; code?: string } | null }>) {
  const rows: T[] = [];
  for (let from = 0; ; from += 1000) {
    const { data, error } = await get(from, from + 999);
    if (error) return { rows, error };
    const part = (data ?? []) as T[];
    rows.push(...part);
    if (part.length < 1000) return { rows, error: null };
  }
}

export async function revenue() {
  const [orders, payouts] = await Promise.all([
    allRows<RevenueOrder>((from, to) => adminDb.from("orders")
      .select("id, seller_clerk_id, item_title, item_image, item_paise, shipping_paise, amount_paise, status, created_at")
      .in("status", [...PAID_STATUSES, "refunded"]).order("created_at", { ascending: false }).order("id").range(from, to)),
    allRows<Payout>((from, to) => adminDb.from("artist_payouts")
      .select("order_id, artist_clerk_id, amount_paise, reference, paid_at").order("id").range(from, to)),
  ]);
  if (orders.error) throw new AdminError(orders.error.message, 500);
  const missing = isMissingTable(payouts.error?.code);
  // Never show amounts as unpaid because the payout list failed to load
  if (payouts.error && !missing) throw new AdminError(payouts.error.message, 500);

  const { totals, artists } = revenueByArtist(orders.rows, payouts.rows);
  const ids = artists.map(a => a.id).filter((id): id is string => !!id);
  const profiles = new Map<string, { username: string | null; display_name: string | null; avatar_url: string | null }>();
  for (let i = 0; i < ids.length; i += 100) {
    const { data } = await adminDb.from("profiles").select("clerk_id, username, display_name, avatar_url").in("clerk_id", ids.slice(i, i + 100));
    for (const p of data ?? []) profiles.set(p.clerk_id, p);
  }
  return {
    missing, totals,
    artists: artists.map(a => {
      const p = a.id ? profiles.get(a.id) : undefined;
      return { ...a, name: p?.display_name || p?.username || "Removed artist", username: p?.username?.trim() || null, avatar: p?.avatar_url ?? null };
    }),
  };
}

// ── Actions ─────────────────────────────────────────────────────────────────

export const HIRE_STATUSES = ["pending", "accepted", "declined", "completed"];
export const ORDER_STATUSES = ["pending", "paid", "processing", "shipped", "delivered", "failed", "refunded"];
/** Statuses an admin may set by hand (payment states only come from Razorpay). */
const ORDER_SETTABLE = ["processing", "shipped", "delivered", "refunded"];

async function notify(userId: string, text: string, sub?: string) {
  await adminDb.from("notifications").insert({
    user_id: userId, type: "system", actor_name: "Ortists team", text, sub_text: sub ?? null,
  }).then(({ error }) => { if (error) console.error("[admin] notify failed:", error.message); });
}

/** Removes a post and everything hanging off it. */
async function removePost(id: string) {
  try { await removeSharedPost(id); } catch (e) { throw new AdminError(e instanceof Error ? e.message : String(e), 500); }
}

export async function postAction(admin: AdminIdentity, id: string, action: string, reason: string | null) {
  const { data: post } = await adminDb.from("posts")
    .select("id, user_id, title, description, category").eq("id", id).maybeSingle();
  if (!post) throw new AdminError("Post not found.", 404);

  if (action === "delete") {
    await removePost(id);
    await notify(post.user_id, `Your post “${post.title}” was removed by the Ortists team.`, reason ?? undefined);
    await logAdminAction(admin, { action: "delete_post", target_type: "post", target_id: id,
      summary: `Deleted post “${post.title}”`, details: { owner: post.user_id, reason } });
    return { ok: true };
  }

  if (action === "unlist") {
    // Take it off sale: drop the price, keep the post in the feed
    let description = post.description;
    try {
      const obj = JSON.parse(post.description ?? "");
      if (obj && typeof obj === "object") { delete obj._price; description = JSON.stringify(obj); }
    } catch { /* plain text description: nothing to strip */ }
    const category = (post.category ?? "").startsWith("gallery:") ? post.category.slice("gallery:".length) || "General" : post.category;
    const { error } = await adminDb.from("posts").update({ description, category }).eq("id", id);
    if (error) throw new AdminError(error.message, 500);
    await adminDb.from("cart_items").delete().eq("post_id", id);
    await notify(post.user_id, `Your artwork “${post.title}” was taken off sale by the Ortists team.`, reason ?? undefined);
    await logAdminAction(admin, { action: "unlist_post", target_type: "post", target_id: id,
      summary: `Took “${post.title}” off sale`, details: { owner: post.user_id, reason } });
    return { ok: true };
  }
  throw new AdminError("Unknown action.");
}

export async function commentAction(admin: AdminIdentity, id: string, action: string) {
  if (action !== "delete") throw new AdminError("Unknown action.");
  const { data: c } = await adminDb.from("comments").select("id, post_id, user_id, text").eq("id", id).maybeSingle();
  if (!c) throw new AdminError("Comment not found.", 404);
  const { error } = await adminDb.from("comments").delete().eq("id", id);
  if (error) throw new AdminError(error.message, 500);
  // Keep the post's comment count right
  const n = await count("comments", q => q.eq("post_id", c.post_id));
  await adminDb.from("posts").update({ comments_count: n }).eq("id", c.post_id);
  await logAdminAction(admin, { action: "delete_comment", target_type: "comment", target_id: id,
    summary: `Deleted comment “${String(c.text).slice(0, 80)}”`, details: { author: c.user_id, post_id: c.post_id } });
  return { ok: true };
}

export async function storyAction(admin: AdminIdentity, id: string, action: string) {
  if (action !== "delete") throw new AdminError("Unknown action.");
  const { data: s } = await adminDb.from("stories").select("id, user_id, author_name").eq("id", id).maybeSingle();
  if (!s) throw new AdminError("Story not found.", 404);
  const { error } = await adminDb.from("stories").delete().eq("id", id);
  if (error) throw new AdminError(error.message, 500);
  await logAdminAction(admin, { action: "delete_story", target_type: "story", target_id: id,
    summary: `Deleted a story by ${s.author_name}`, details: { author: s.user_id } });
  return { ok: true };
}

export async function hireAction(admin: AdminIdentity, id: string, action: string, value: string | null) {
  const { data: h } = await adminDb.from("hire_requests").select("id, project_title, status, client_id, artist_clerk_id").eq("id", id).maybeSingle();
  if (!h) throw new AdminError("Hire request not found.", 404);

  if (action === "status") {
    if (!value || !HIRE_STATUSES.includes(value)) throw new AdminError("Unknown status.");
    const patch: Record<string, unknown> = { status: value, updated_at: new Date().toISOString() };
    if (value === "completed") patch.completed_at = new Date().toISOString();
    const { error } = await adminDb.from("hire_requests").update(patch).eq("id", id);
    if (error) throw new AdminError(error.message, 500);
    await logAdminAction(admin, { action: "hire_status", target_type: "hire", target_id: id,
      summary: `Hire “${h.project_title}”: ${h.status} → ${value}`, details: { from: h.status, to: value } });
    return { ok: true };
  }
  if (action === "delete") {
    const { error } = await adminDb.from("hire_requests").delete().eq("id", id);
    if (error) throw new AdminError(error.message, 500);
    await logAdminAction(admin, { action: "delete_hire", target_type: "hire", target_id: id,
      summary: `Deleted hire request “${h.project_title}”`, details: { client: h.client_id, artist: h.artist_clerk_id, status: h.status } });
    return { ok: true };
  }
  throw new AdminError("Unknown action.");
}

export async function orderAction(admin: AdminIdentity, id: string, action: string, value: string | null) {
  const { data: o } = await adminDb.from("orders").select("id, razorpay_order_id, item_title, status, shiprocket_order_id").eq("id", id).maybeSingle();
  if (!o) throw new AdminError("Order not found.", 404);

  if (action === "retry_shipping") {
    if (o.status !== "paid" || o.shiprocket_order_id) {
      throw new AdminError("Only paid orders that are not booked with Shiprocket yet can be retried.");
    }
    await shipPaidOrders(o.razorpay_order_id);
    const { data: after } = await adminDb.from("orders").select("status, shiprocket_order_id, awb_code").eq("id", id).maybeSingle();
    await logAdminAction(admin, { action: "retry_shipping", target_type: "order", target_id: id,
      summary: `Retried Shiprocket booking for “${o.item_title ?? "order"}”`, details: { result: after } });
    if (!after?.shiprocket_order_id) {
      throw new AdminError("Shiprocket booking failed again. Check the server log for “[shipping]” to see why.", 502);
    }
    return { ok: true, booked: true, awb: after.awb_code ?? null };
  }

  if (action === "status") {
    if (!value || !ORDER_SETTABLE.includes(value)) throw new AdminError("This status can't be set by hand.");
    if (["pending", "failed"].includes(o.status)) throw new AdminError("This order was never paid.");
    const { error } = await adminDb.from("orders").update({ status: value }).eq("id", id);
    if (error) throw new AdminError(error.message, 500);
    await logAdminAction(admin, { action: "order_status", target_type: "order", target_id: id,
      summary: `Order “${o.item_title ?? id}”: ${o.status} → ${value}`, details: { from: o.status, to: value } });
    return { ok: true };
  }
  throw new AdminError("Unknown action.");
}

export async function userAction(admin: AdminIdentity, clerkId: string, action: string, reason: string | null) {
  if (clerkId === admin.userId) throw new AdminError("You can't do this to your own account.");
  const clerk = await clerkClient();
  const { data: profile } = await adminDb.from("profiles").select("display_name, username").eq("clerk_id", clerkId).maybeSingle();
  const label = profile?.display_name || profile?.username || clerkId;

  if (action === "ban" || action === "unban") {
    try {
      if (action === "ban") await clerk.users.banUser(clerkId);
      else await clerk.users.unbanUser(clerkId);
    } catch (e) {
      throw new AdminError(`Clerk refused: ${e instanceof Error ? e.message : "unknown error"}`, 502);
    }
    await logAdminAction(admin, { action: `${action}_user`, target_type: "user", target_id: clerkId,
      summary: `${action === "ban" ? "Banned" : "Unbanned"} ${label}`, details: { reason } });
    return { ok: true };
  }

  if (action === "delete_content") {
    const posts = await removeUserContent(clerkId);
    await logAdminAction(admin, { action: "delete_user_content", target_type: "user", target_id: clerkId,
      summary: `Deleted all posts, comments and stories of ${label}`, details: { posts, reason } });
    return { ok: true };
  }

  if (action === "delete") {
    let posts: number;
    try {
      ({ posts } = await deleteAccount(clerkId));
    } catch (e) {
      throw new AdminError(e instanceof Error ? e.message : String(e), 502);
    }
    await logAdminAction(admin, { action: "delete_user", target_type: "user", target_id: clerkId,
      summary: `Deleted the account of ${label}`, details: { posts, reason } });
    return { ok: true };
  }
  throw new AdminError("Unknown action.");
}

/** Records (or undoes the record of) money sent to an artist. Never moves money itself. */
export async function payoutAction(admin: AdminIdentity, artistId: string, action: string, value: string | null, reference: string | null) {
  const ids = [...new Set((value ?? "").split(",").map(v => v.trim()).filter(Boolean))];
  if (!ids.length) throw new AdminError("No orders selected.");
  const { data: profile } = await adminDb.from("profiles").select("display_name, username").eq("clerk_id", artistId).maybeSingle();
  const name = profile?.display_name || profile?.username || artistId;
  const fail = (error: { message: string; code?: string }): never => {
    if (isMissingTable(error.code)) throw new AdminError(PAYOUTS_MISSING);
    if (error.code === "23505") throw new AdminError("One of these orders was already paid out. Refresh and try again.", 409);
    throw new AdminError(error.message, 500);
  };
  const rupees = (paise: number) => `₹${Math.round(paise / 100).toLocaleString("en-IN")}`;

  if (action === "pay") {
    if (ids.length > 100) throw new AdminError("Record at most 100 orders at a time.");
    // The amount always comes from the order itself, never from the browser
    const { data: orders, error } = await adminDb.from("orders")
      .select("id, item_paise, shipping_paise, amount_paise").in("id", ids).eq("seller_clerk_id", artistId).eq("status", "delivered");
    if (error) fail(error);
    if (orders?.length !== ids.length) throw new AdminError("Some of these orders are no longer due. Refresh and try again.", 409);
    const rows = orders.map(o => ({ order_id: o.id, artist_clerk_id: artistId, amount_paise: artistSharePaise(o), reference, admin_id: admin.userId }));
    // One insert: either every order is recorded or none is
    const { error: insErr } = await adminDb.from("artist_payouts").insert(rows);
    if (insErr) fail(insErr);
    const total = rows.reduce((n, r) => n + r.amount_paise, 0);
    await logAdminAction(admin, { action: "artist_payout", target_type: "user", target_id: artistId,
      summary: `Recorded ${rupees(total)} paid to ${name}`, details: { orders: ids, amount_paise: total, reference } });
    return { ok: true };
  }

  if (action === "undo") {
    const { data: removed, error } = await adminDb.from("artist_payouts").delete()
      .eq("order_id", ids[0]).eq("artist_clerk_id", artistId).select("amount_paise, reference, paid_at").maybeSingle();
    if (error) fail(error);
    if (!removed) throw new AdminError("This payout was already removed.", 404);
    await logAdminAction(admin, { action: "undo_payout", target_type: "user", target_id: artistId,
      summary: `Removed the record of ${rupees(removed.amount_paise)} paid to ${name}`, details: { order: ids[0], ...removed } });
    return { ok: true };
  }
  throw new AdminError("Unknown action.");
}
