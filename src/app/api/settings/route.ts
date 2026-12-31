import { adminDb } from "@/utils/supabase/admin";
import { NextRequest, NextResponse } from "next/server";
import { requireUser } from "@/lib/apiAuth";
import { deleteAccount } from "@/lib/accountDeletion";

// GET /api/settings?userId=... — fetch user settings object
export async function GET(req: NextRequest) {
  const me = await requireUser(req.nextUrl.searchParams.get("userId"));
  if (me.error) return me.error;
  const userId = me.userId;

  const { data } = await adminDb
    .from("profiles")
    .select("settings")
    .eq("clerk_id", userId)
    .maybeSingle();

  return NextResponse.json({ settings: data?.settings ?? {} });
}

// PATCH /api/settings — {userId, settings} — deep-merges and saves
export async function PATCH(req: NextRequest) {
  const { userId: claimed, settings } = await req.json().catch(() => ({}));
  const me = await requireUser(claimed);
  if (me.error) return me.error;
  const userId = me.userId;

  const { data: existing } = await adminDb
    .from("profiles")
    .select("settings")
    .eq("clerk_id", userId)
    .maybeSingle();

  const merged = { ...(existing?.settings ?? {}), ...settings };

  const { error } = await adminDb
    .from("profiles")
    .update({ settings: merged, updated_at: new Date().toISOString() })
    .eq("clerk_id", userId);

  if (error) return NextResponse.json({ error: error.message }, { status: 500 });
  return NextResponse.json({ ok: true, settings: merged });
}

// DELETE /api/settings — {userId} — deletes the account: all user data and the
// Clerk login (server-side, so the website and the app work the same way).
export async function DELETE(req: NextRequest) {
  const { userId: claimed } = await req.json().catch(() => ({}));
  const me = await requireUser(claimed);
  if (me.error) return me.error;
  try {
    await deleteAccount(me.userId);
  } catch (e) {
    return NextResponse.json({ error: e instanceof Error ? e.message : "Could not delete the account" }, { status: 500 });
  }
  return NextResponse.json({ ok: true });
}
