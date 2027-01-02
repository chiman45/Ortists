"use client";

import { useState } from "react";
import { toast } from "sonner";
import { Ban, Check, CircleSlash, ExternalLink, RefreshCw, Tag, Trash2, Truck, UserCheck } from "lucide-react";
import type { ActivityRow, CommentRow, HireRow, LogRow, OrderRow, PostRow, StoryRow, UserRow } from "./types";
import { DataTable, Lead, RowMenu, Select, Status, When, act, ago, num, rupees, useDebounced, usePaged, type Confirm, type Tone } from "./ui";

interface Props {
  confirm: Confirm;
  /** Called after a change, so the overview numbers and badges stay right. */
  changed: () => void;
}

const dash = <span style={{ color: "var(--text-5)" }}>—</span>;
const userLink = (username: string | null) => username?.trim() ? `/u/${encodeURIComponent(username.trim())}` : null;
const cap = (t: string) => t.charAt(0).toUpperCase() + t.slice(1);

export function UsersSection({ confirm, changed }: Props) {
  const [search, setSearch] = useState("");
  const q = useDebounced(search);
  const list = usePaged<UserRow>("users", { q });
  const finish = (msg: string) => { toast.success(msg); list.reload(); changed(); };

  return (
    <DataTable title="Users" list={list} rowKey={u => u.clerk_id} search={search} onSearch={setSearch} placeholder="Name, username or phone"
      columns={[
        { head: "User", cell: u => <Lead image={u.avatar_url} round title={u.display_name || u.username || "Unnamed"} href={userLink(u.username)} sub={u.username ? `@${u.username.trim()}` : "No username"} /> },
        { head: "Status", cell: u => u.banned ? <Status tone="bad">Banned</Status> : u.inClerk ? <Status tone="good">Active</Status> : <Status tone="warn">No login</Status> },
        { head: "Role", cell: u => u.role ? cap(u.role) : dash },
        { head: "Email", cell: u => u.email ?? dash },
        { head: "Phone", cell: u => u.phone || dash },
        { head: "Posts", num: true, cell: u => num(u.posts) },
        { head: "Followers", num: true, cell: u => num(u.followers_count ?? 0) },
        { head: "Last active", cell: u => <When at={u.lastActiveAt} /> },
        { head: "Joined", cell: u => <When at={u.created_at} /> },
        { head: "Actions", menu: true, cell: u => {
          const name = u.display_name || u.username || "Unnamed";
          const profile = userLink(u.username);
          return <RowMenu label={name} items={[
            !!profile && { label: "View profile", icon: ExternalLink, href: profile },
            u.banned
              ? { label: "Unban", icon: UserCheck, disabled: !u.inClerk, onClick: () => confirm({
                  title: `Unban ${name}?`, body: "They will be able to sign in again.", confirmLabel: "Unban", withReason: true,
                  run: async r => { await act("users", u.clerk_id, { action: "unban", reason: r }); finish(`${name} unbanned`); },
                }) }
              : { label: "Ban user", icon: Ban, danger: true, disabled: !u.inClerk, onClick: () => confirm({
                  title: `Ban ${name}?`, body: "They are signed out everywhere and can't sign in until you unban them. Their posts stay visible. Use “Delete content” to remove those.",
                  confirmLabel: "Ban user", danger: true, withReason: true,
                  run: async r => { await act("users", u.clerk_id, { action: "ban", reason: r }); finish(`${name} banned`); },
                }) },
            { label: "Delete content", icon: CircleSlash, danger: true, onClick: () => confirm({
              title: `Delete everything ${name} posted?`, body: `All ${u.posts} posts, their comments and stories will be removed for good. The account itself stays.`,
              confirmLabel: "Delete content", danger: true, withReason: true, typeToConfirm: "DELETE",
              run: async r => { await act("users", u.clerk_id, { action: "delete_content", reason: r }); finish("Content deleted"); },
            }) },
            { label: "Delete account", icon: Trash2, danger: true, onClick: () => confirm({
              title: `Delete ${name}'s account?`,
              body: "This removes their login, profile, posts, comments, stories, likes, follows, cart and addresses. It can't be undone.\nOrders and hire requests are kept as records.",
              confirmLabel: "Delete account", danger: true, withReason: true, typeToConfirm: "DELETE",
              run: async r => { await act("users", u.clerk_id, { action: "delete", reason: r }); finish("Account deleted"); },
            }) },
          ]} />;
        } },
      ]} />
  );
}

export function PostsSection({ confirm, changed }: Props) {
  const [search, setSearch] = useState("");
  const [kind, setKind] = useState("");
  const q = useDebounced(search);
  const list = usePaged<PostRow>("posts", { q, kind });
  const finish = (msg: string) => { toast.success(msg); list.reload(); changed(); };

  return (
    <DataTable title="Posts" list={list} rowKey={p => p.id} search={search} onSearch={setSearch} placeholder="Title or artist"
      filters={<Select label="Show" value={kind} onChange={setKind} options={[["", "All posts"], ["gallery", "For sale"], ["feed", "Feed only"]]} />}
      columns={[
        { head: "Post", cell: p => <Lead image={p.image} title={p.title || "Untitled"} href={`/feed/${p.id}`} /> },
        { head: "Artist", cell: p => p.author_name },
        { head: "Category", cell: p => (p.category ?? "").replace(/^gallery:/, "") || dash },
        { head: "Listing", cell: p => p.forSale ? <Status tone="good">For sale</Status> : <Status>Feed only</Status> },
        { head: "Artist price", num: true, cell: p => p.forSale && p.price ? <span style={{ color: "var(--text-1)" }}>{p.price}</span> : dash },
        { head: "Likes", num: true, cell: p => num(p.likes) },
        { head: "Comments", num: true, cell: p => num(p.comments) },
        { head: "Saves", num: true, cell: p => num(p.saves) },
        { head: "Posted", cell: p => <When at={p.created_at} /> },
        { head: "Actions", menu: true, cell: p => <RowMenu label={p.title} items={[
          { label: "Open post", icon: ExternalLink, href: `/feed/${p.id}` },
          p.forSale && { label: "Take off sale", icon: Tag, onClick: () => confirm({
            title: `Take “${p.title}” off sale?`, body: "The price is removed and it disappears from the gallery and from carts. The post stays in the feed.",
            confirmLabel: "Take off sale", withReason: true,
            run: async r => { await act("posts", p.id, { action: "unlist", reason: r }); finish("Taken off sale"); },
          }) },
          { label: "Delete post", icon: Trash2, danger: true, onClick: () => confirm({
            title: `Delete “${p.title}”?`, body: "The post, its comments, likes and saves are removed for good. The artist is notified.",
            confirmLabel: "Delete post", danger: true, withReason: true,
            run: async r => { await act("posts", p.id, { action: "delete", reason: r }); finish("Post deleted"); },
          }) },
        ]} /> },
      ]} />
  );
}

export function CommentsSection({ confirm, changed }: Props) {
  const [search, setSearch] = useState("");
  const q = useDebounced(search);
  const list = usePaged<CommentRow>("comments", { q });

  return (
    <DataTable title="Comments" list={list} rowKey={c => c.id} search={search} onSearch={setSearch} placeholder="Comment or author"
      columns={[
        { head: "Author", cell: c => <Lead image={c.author_avatar} round title={c.author_name} /> },
        { head: "Comment", cell: c => <p className="whitespace-pre-wrap break-words min-w-[240px] max-w-[640px]" style={{ color: "var(--text-1)" }}>{c.text}</p> },
        { head: "On post", cell: c => <a href={`/feed/${c.post_id}`} target="_blank" rel="noopener noreferrer" className="block truncate max-w-[240px] hover:underline underline-offset-2">{c.post_title ?? "Open post"}</a> },
        { head: "Posted", cell: c => <When at={c.created_at} /> },
        { head: "Actions", menu: true, cell: c => <RowMenu label={`comment by ${c.author_name}`} items={[
          { label: "Open post", icon: ExternalLink, href: `/feed/${c.post_id}` },
          { label: "Delete comment", icon: Trash2, danger: true, onClick: () => confirm({
            title: "Delete this comment?", body: `“${c.text.slice(0, 200)}”`, confirmLabel: "Delete comment", danger: true,
            run: async () => { await act("comments", c.id, { action: "delete" }); toast.success("Comment deleted"); list.reload(); changed(); },
          }) },
        ]} /> },
      ]} />
  );
}

export function StoriesSection({ confirm, changed }: Props) {
  const list = usePaged<StoryRow>("stories", {});
  return (
    <DataTable title="Stories" hint="Stories disappear by themselves after 24 hours." list={list} rowKey={r => r.id}
      columns={[
        { head: "Story", cell: r => <Lead image={r.image_url} title={r.author_name} href={r.image_url} sub={`@${r.author_username}`} /> },
        { head: "Status", cell: r => r.active ? <Status tone="good">Live</Status> : <Status>Expired</Status> },
        { head: "Added", cell: r => <When at={r.created_at} /> },
        { head: "Actions", menu: true, cell: r => <RowMenu label={`story by ${r.author_name}`} items={[
          { label: "View image", icon: ExternalLink, href: r.image_url },
          { label: "Delete story", icon: Trash2, danger: true, onClick: () => confirm({
            title: `Delete this story by ${r.author_name}?`, body: "It is removed straight away.", confirmLabel: "Delete story", danger: true,
            run: async () => { await act("stories", r.id, { action: "delete" }); toast.success("Story deleted"); list.reload(); changed(); },
          }) },
        ]} /> },
      ]} />
  );
}

const HIRE_TONE: Record<string, Tone> = { pending: "warn", accepted: "info", completed: "good", declined: "bad" };
const HIRE_STATUSES = ["pending", "accepted", "completed", "declined"];

export function HiresSection({ confirm, changed }: Props) {
  const [search, setSearch] = useState("");
  const [status, setStatus] = useState("");
  const q = useDebounced(search);
  const list = usePaged<HireRow>("hires", { q, status });
  const finish = (msg: string) => { toast.success(msg); list.reload(); changed(); };

  return (
    <DataTable title="Hire requests" list={list} rowKey={h => h.id} search={search} onSearch={setSearch} placeholder="Project, client or artist"
      filters={<Select label="Status" value={status} onChange={setStatus} options={[["", "All statuses"], ...HIRE_STATUSES.map((v): [string, string] => [v, cap(v)])]} />}
      columns={[
        { head: "Project", cell: h => <Lead title={h.project_title} href={`/hiring/projects/${h.id}`} /> },
        { head: "Status", cell: h => <Status tone={HIRE_TONE[h.status]}>{h.status}</Status> },
        { head: "Client", cell: h => h.client_name ?? dash },
        { head: "Artist", cell: h => h.artist_name },
        { head: "Budget", num: true, cell: h => h.budget != null
          ? <span style={{ color: "var(--text-1)" }}>{h.currency === "INR" || !h.currency ? "₹" : `${h.currency} `}{num(Number(h.budget))}</span> : dash },
        { head: "Due", cell: h => h.deadline || dash },
        { head: "Sent", cell: h => <When at={h.created_at} /> },
        { head: "Actions", menu: true, cell: h => <RowMenu label={h.project_title} items={[
          { label: "Open project", icon: ExternalLink, href: `/hiring/projects/${h.id}` },
          ...HIRE_STATUSES.filter(v => v !== h.status).map(v => ({ label: `Set to ${v}`, icon: Check, onClick: () => confirm({
            title: `Set “${h.project_title}” to ${v}?`, body: `Status changes from ${h.status} to ${v}. Both people see the new status.`, confirmLabel: "Change status",
            run: async () => { await act("hires", h.id, { action: "status", value: v }); finish("Status changed"); },
          }) })),
          { label: "Delete request", icon: Trash2, danger: true, onClick: () => confirm({
            title: `Delete “${h.project_title}”?`, body: "The hire request is removed for both people. Its chat stays.", confirmLabel: "Delete request", danger: true, typeToConfirm: "DELETE",
            run: async () => { await act("hires", h.id, { action: "delete" }); finish("Hire request deleted"); },
          }) },
        ]} /> },
      ]} />
  );
}

const ORDER_TONE: Record<string, Tone> = {
  pending: "neutral", paid: "warn", processing: "info", shipped: "info", delivered: "good", failed: "bad", refunded: "bad",
};

export function OrdersSection({ confirm, changed }: Props) {
  const [search, setSearch] = useState("");
  const [status, setStatus] = useState("");
  const q = useDebounced(search);
  const list = usePaged<OrderRow>("orders", { q, status });
  const finish = (msg: string) => { toast.success(msg); list.reload(); changed(); };

  return (
    <DataTable title="Orders" hint="Refund in the Razorpay dashboard first, then mark the order refunded here." list={list} rowKey={o => o.id}
      search={search} onSearch={setSearch} placeholder="Artwork, buyer, payment ID or AWB"
      filters={<Select label="Status" value={status} onChange={setStatus} options={[["", "All orders"], ["paid", "Paid, to book"], ["processing", "Processing"], ["shipped", "Shipped"], ["delivered", "Delivered"], ["pending", "Never paid"], ["failed", "Failed"], ["refunded", "Refunded"]]} />}
      columns={[
        { head: "Artwork", cell: o => <Lead image={o.item_image} title={o.item_title ?? "Artwork"} /> },
        { head: "Status", cell: o => <Status tone={ORDER_TONE[o.status]}>{o.status === "pending" ? "Never paid" : o.status === "paid" && !o.shiprocket_order_id ? "Paid, not booked" : o.status}</Status> },
        { head: "Total", num: true, cell: o => (
          <span title={`${rupees(o.item_paise)} artwork + ${rupees(o.shipping_paise)} delivery`}>
            <span style={{ color: "var(--text-1)" }}>{rupees(o.amount_paise)}</span>
            <span className="block text-xs" style={{ color: "var(--text-4)" }}>incl. {rupees(o.shipping_paise)} delivery</span>
          </span>
        ) },
        { head: "Buyer", cell: o => <span title={o.shipping_phone ?? undefined}>{o.shipping_name ?? dash}</span> },
        { head: "Ship to", cell: o => [o.shipping_city, o.shipping_pincode].filter(Boolean).join(" ") || dash },
        { head: "Shipment", cell: o => o.awb_code ? `${o.courier_name ?? "AWB"} ${o.awb_code}` : o.shiprocket_order_id ? `Shiprocket #${o.shiprocket_order_id}` : dash },
        { head: "Razorpay ID", cell: o => <span className="text-xs">{o.razorpay_payment_id ?? o.razorpay_order_id}</span> },
        { head: "Placed", cell: o => <When at={o.created_at} /> },
        { head: "Actions", menu: true, cell: o => {
          const items = [
            o.tracking_url && { label: "Track shipment", icon: Truck, href: o.tracking_url },
            o.status === "paid" && !o.shiprocket_order_id && { label: "Retry Shiprocket booking", icon: RefreshCw, onClick: () => confirm({
              title: "Book this shipment with Shiprocket again?", body: "Creates the Shiprocket order, assigns the cheapest courier and books the pickup. The courier charge is taken from the Shiprocket wallet.",
              confirmLabel: "Retry booking",
              run: async () => { await act("orders", o.id, { action: "retry_shipping" }); finish("Booked with Shiprocket"); },
            }) },
            ...(["pending", "failed"].includes(o.status) ? [] : ["processing", "shipped", "delivered", "refunded"].filter(v => v !== o.status).map(v => ({
              label: `Mark ${v}`, icon: Check, danger: v === "refunded", onClick: () => confirm({
                title: `Mark this order ${v}?`,
                body: v === "refunded" ? "Only do this after the money has been refunded in the Razorpay dashboard. Marking it here does not move any money." : `Status changes from ${o.status} to ${v}. The buyer sees it on their order page.`,
                confirmLabel: `Mark ${v}`, danger: v === "refunded",
                run: async () => { await act("orders", o.id, { action: "status", value: v }); finish("Order updated"); },
              }),
            }))),
          ].filter(i => !!i);
          return items.length ? <RowMenu label={o.item_title ?? "order"} items={items} /> : null;
        } },
      ]} />
  );
}

/** Everything recorded on the site, in the words the overview uses too. */
export const ACTIVITY_KINDS: Record<string, string> = {
  signup: "Signup", post: "Post", comment: "Comment", like: "Like", save: "Save", follow: "Follow",
  rating: "Rating", story: "Story", order: "Order", hire: "Hire request", admin: "Admin",
};

const logTime = (at: string) =>
  new Date(at).toLocaleString("en-IN", { day: "numeric", month: "short", year: "numeric", hour: "numeric", minute: "2-digit" });

export function ActivitySection() {
  const [search, setSearch] = useState("");
  const [kind, setKind] = useState("");
  const [period, setPeriod] = useState("");
  const q = useDebounced(search);
  const list = usePaged<ActivityRow>("activity", { q, kind, period });

  return (
    <DataTable title="Activity log" hint="Everything people do on Ortists, newest first. Deleted items drop out." list={list} rowKey={a => a.id}
      search={search} onSearch={setSearch} placeholder="Person" empty="No activity matches these filters."
      filters={<>
        <Select label="Activity type" value={kind} onChange={setKind} options={[["", "All types"], ...Object.entries(ACTIVITY_KINDS)]} />
        <Select label="Period" value={period} onChange={setPeriod} options={[["", "All time"], ["day", "Last 24 hours"], ["week", "Last 7 days"], ["month", "Last 30 days"]]} />
      </>}
      columns={[
        { head: "Person", cell: a => <Lead image={a.avatar} round title={a.who} href={userLink(a.username)} sub={a.username ? `@${a.username}` : undefined} /> },
        { head: "Type", cell: a => ACTIVITY_KINDS[a.kind] ?? a.kind },
        { head: "Activity", cell: a => (
          <span className="block truncate max-w-[280px] md:max-w-[520px]">
            {a.text}{" "}
            {a.target && (a.link
              ? <a href={a.link} target="_blank" rel="noopener noreferrer" className="font-medium hover:underline underline-offset-2" style={{ color: "var(--text-1)" }}>{a.target}</a>
              : <span className="font-medium" style={{ color: "var(--text-1)" }}>{a.target}</span>)}
          </span>
        ) },
        { head: "Details", cell: a => a.detail ? <span className="block truncate max-w-[320px]" title={a.detail}>{a.kind === "comment" ? `“${a.detail}”` : cap(a.detail)}</span> : dash },
        { head: "Time", cell: a => <span className="tabular-nums" title={ago(a.at)}>{logTime(a.at)}</span> },
      ]} />
  );
}

export function LogSection() {
  const list = usePaged<LogRow>("log", {});
  return (
    <DataTable title="Admin log" hint="Every action taken in this console, newest first." list={list} rowKey={l => l.id}
      empty={list.data?.missing
        ? "The log table doesn't exist yet. Run supabase/migrations/022_admin_actions.sql in the Supabase SQL editor to start recording."
        : "No admin actions yet."}
      columns={[
        { head: "What happened", cell: l => <span className="block whitespace-normal min-w-[240px]" style={{ color: "var(--text-1)" }}>{l.summary ?? `${l.action} ${l.target_type} ${l.target_id}`}</span> },
        { head: "Type", cell: l => cap(l.action.replace(/_/g, " ")) },
        { head: "Reason", cell: l => typeof l.details?.reason === "string" && l.details.reason ? <span className="block whitespace-normal max-w-[360px]">{l.details.reason}</span> : dash },
        { head: "Admin", cell: l => l.admin_name ?? l.admin_id },
        { head: "When", cell: l => <When at={l.created_at} /> },
      ]} />
  );
}
