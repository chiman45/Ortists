import type { Metadata } from "next";
import { notFound } from "next/navigation";
import { currentAdmin } from "@/lib/admin";
import AdminConsole from "./AdminConsole";

export const dynamic = "force-dynamic";

export const metadata: Metadata = {
  title: "Admin — Ortists",
  robots: { index: false, follow: false },
};

const TABS = ["overview", "users", "posts", "comments", "stories", "hires", "orders", "revenue", "activity", "log"] as const;
type Tab = (typeof TABS)[number];

// Admin console. Signed-out visitors are sent to login by the middleware;
// signed-in users who are not admins get the normal 404 page, so the console
// looks like it doesn't exist.
export default async function AdminPage({ searchParams }: { searchParams: Promise<{ tab?: string }> }) {
  const admin = await currentAdmin();
  if (!admin) notFound();
  const { tab } = await searchParams;
  const initialTab: Tab = TABS.includes(tab as Tab) ? (tab as Tab) : "overview";
  return <AdminConsole adminName={admin.name} initialTab={initialTab} />;
}
