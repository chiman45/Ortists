import { adminDb } from "@/utils/supabase/admin";
import { NextRequest, NextResponse } from "next/server";
import { requireUser } from "@/lib/apiAuth";

// GET /api/signed-url?path=<storage-path>&bucket=<bucket>&convId=<conversationId>
//
// Returns a signed URL valid for 1 hour.
// Private buckets (message-media, deliverables): the caller must be one of the
// two people on the project that owns convId, AND the file must have been sent
// in that conversation. Otherwise anyone in any conversation could open any
// private file by guessing or copying its path.
const PRIVATE = new Set(["message-media", "deliverables"]);
const ALLOWED = new Set(["message-media", "deliverables", "post-media", "avatars", "artwork"]);

export async function GET(req: NextRequest) {
  const { searchParams } = new URL(req.url);
  const path   = searchParams.get("path");
  const bucket = searchParams.get("bucket") ?? "message-media";
  const convId = searchParams.get("convId");

  const me = await requireUser(searchParams.get("userId"));
  if (me.error) return me.error;
  const userId = me.userId;

  if (!path) return NextResponse.json({ error: "path required" }, { status: 400 });
  if (!ALLOWED.has(bucket)) return NextResponse.json({ error: "Invalid bucket" }, { status: 400 });

  if (PRIVATE.has(bucket)) {
    if (!convId) return NextResponse.json({ error: "convId required for private files" }, { status: 400 });

    // 1. The caller is the client or the artist on the project for this conversation
    const { data: hr } = await adminDb
      .from("hire_requests")
      .select("id")
      .eq("conversation_id", convId)
      .or(`client_id.eq.${userId},artist_clerk_id.eq.${userId}`)
      .limit(1)
      .maybeSingle();
    if (!hr) return NextResponse.json({ error: "Forbidden" }, { status: 403 });

    // 2. The file was actually sent in this conversation (file messages carry their storage path)
    const pattern = `%${path.replace(/[\\%_]/g, c => `\\${c}`)}%`;
    const { data: msg } = await adminDb
      .from("messages")
      .select("id")
      .eq("conversation_id", convId)
      .ilike("text", pattern)
      .limit(1)
      .maybeSingle();
    if (!msg) return NextResponse.json({ error: "Forbidden" }, { status: 403 });
  }

  const { data, error } = await adminDb.storage.from(bucket).createSignedUrl(path, 3600);
  if (error || !data?.signedUrl) {
    return NextResponse.json({ error: error?.message ?? "Failed to sign URL" }, { status: 500 });
  }
  return NextResponse.json({ url: data.signedUrl });
}
