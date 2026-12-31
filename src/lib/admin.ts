// Server-only: who is an admin, and the audit log of what admins do.
//
// A user is an admin when ANY of these is true:
//   • their Clerk user id is listed in ADMIN_CLERK_IDS (comma separated)
//   • one of their VERIFIED email addresses is listed in ADMIN_EMAILS (comma separated)
//   • their Clerk public metadata has { "role": "admin" } (set in the Clerk dashboard)
// None of these can be changed by the user themselves.
import { auth, clerkClient } from "@clerk/nextjs/server";
import { NextResponse } from "next/server";
import { adminDb } from "@/utils/supabase/admin";

const list = (v: string | undefined) =>
  (v ?? "").split(",").map(s => s.trim().toLowerCase()).filter(Boolean);

export interface AdminIdentity { userId: string; name: string }

/** The admin's identity, or null when this Clerk user is not an admin. */
export async function adminIdentity(userId: string | null | undefined): Promise<AdminIdentity | null> {
  if (!userId) return null;
  let user;
  try {
    user = await (await clerkClient()).users.getUser(userId);
  } catch {
    return null;
  }
  if (user.banned || user.locked) return null;

  const ids = list(process.env.ADMIN_CLERK_IDS);
  const emails = list(process.env.ADMIN_EMAILS);
  const verifiedEmails = user.emailAddresses
    .filter(e => e.verification?.status === "verified")
    .map(e => e.emailAddress.toLowerCase());
  const metaRole = (user.publicMetadata as { role?: unknown } | null)?.role;

  const ok = ids.includes(userId.toLowerCase())
    || verifiedEmails.some(e => emails.includes(e))
    || metaRole === "admin";
  if (!ok) return null;

  const name = [user.firstName, user.lastName].filter(Boolean).join(" ")
    || user.username || verifiedEmails[0] || userId;
  return { userId, name };
}

/** For pages: the signed-in admin, or null (the caller should show a 404). */
export async function currentAdmin(): Promise<AdminIdentity | null> {
  return adminIdentity((await auth()).userId);
}

/**
 * For admin API routes. Non-admins get a plain 404 so the admin API looks
 * like it doesn't exist.
 */
export async function requireAdmin(): Promise<
  { admin: AdminIdentity; error?: undefined } | { admin?: undefined; error: NextResponse }
> {
  const admin = await currentAdmin();
  if (!admin) return { error: NextResponse.json({ error: "Not found" }, { status: 404 }) };
  return { admin };
}

/** Records an admin action. Never throws: a missing log table must not block moderation. */
export async function logAdminAction(
  admin: AdminIdentity,
  entry: { action: string; target_type: string; target_id: string; summary?: string; details?: Record<string, unknown> },
): Promise<void> {
  const { error } = await adminDb.from("admin_actions").insert({
    admin_id: admin.userId,
    admin_name: admin.name,
    action: entry.action,
    target_type: entry.target_type,
    target_id: entry.target_id,
    summary: entry.summary ?? null,
    details: entry.details ?? {},
  });
  if (error) console.error("[admin] could not write audit log:", error.message);
}
