// What /api/admin returns (see src/lib/adminData.ts)

import type { RevenueLine, RevenueTotals } from "@/lib/revenue";

export type Tab = "overview" | "users" | "posts" | "comments" | "stories" | "hires" | "orders" | "revenue" | "activity" | "log";

export interface Paged<T> { total: number; page: number; pageSize: number; rows: T[]; missing?: boolean }

export interface TrendTotals { users: number; posts: number; orders: number; revenuePaise: number; hires: number; messages: number }

export interface Overview {
  trend: { days: number; daily: ({ date: string } & TrendTotals)[]; previous: TrendTotals };
  users: { total: number; newThisWeek: number; artists: number; clients: number };
  content: { posts: number; postsThisWeek: number; galleryListings: number; comments: number; commentsToday: number; activeStories: number };
  hires: { pending: number; accepted: number; completed: number; declined: number };
  orders: { awaitingShipment: number; processing: number; shipped: number; delivered: number; unpaid: number; revenuePaise: number };
  messaging: { conversations: number; messagesToday: number };
  activity: { kind: string; id: string; at: string; who: string; text: string; link: string | null; image: string | null }[];
}

export interface UserRow {
  clerk_id: string; username: string | null; display_name: string | null; avatar_url: string | null; role: string | null;
  phone: string | null; location: string | null; followers_count: number | null; created_at: string;
  email: string | null; banned: boolean; inClerk: boolean; lastActiveAt: number | null; posts: number;
}

export interface PostRow {
  id: string; user_id: string; author_name: string; author_username: string; title: string; image: string | null;
  category: string | null; forSale: boolean; price: string | null; likes: number; comments: number; saves: number; created_at: string;
}

export interface CommentRow { id: string; user_id: string; author_name: string; author_avatar: string | null; post_id: string; post_title: string | null; text: string; created_at: string }

export interface StoryRow { id: string; user_id: string; author_name: string; author_username: string; image_url: string; created_at: string; expires_at: string; active: boolean }

export interface HireRow {
  id: string; project_title: string; client_id: string; client_name: string | null; artist_clerk_id: string | null; artist_name: string;
  budget: number | null; currency: string | null; deadline: string | null; status: string; created_at: string;
}

export interface OrderRow {
  id: string; razorpay_order_id: string; razorpay_payment_id: string | null; item_title: string | null; item_image: string | null;
  item_paise: number | null; shipping_paise: number | null; amount_paise: number; status: string; shipping_name: string | null;
  shipping_phone: string | null; shipping_city: string | null; shipping_state: string | null; shipping_pincode: string | null;
  shiprocket_order_id: number | null; awb_code: string | null; courier_name: string | null; tracking_url: string | null; created_at: string;
}

export interface RevenueArtist extends RevenueTotals {
  id: string | null; name: string; username: string | null; avatar: string | null; lines: RevenueLine[];
}
/** `missing`: the payouts table hasn't been created yet */
export interface Revenue { missing: boolean; totals: RevenueTotals; artists: RevenueArtist[] }

export interface ActivityRow {
  id: string; kind: string; at: string; who: string; username: string | null; avatar: string | null;
  /** "Liked" + target "Ancient China" (linked when it still exists) + an extra detail */
  text: string; target: string | null; link: string | null; detail: string | null;
}

export interface LogRow { id: string; admin_name: string | null; admin_id: string; action: string; target_type: string; target_id: string; summary: string | null; details: Record<string, unknown>; created_at: string }
