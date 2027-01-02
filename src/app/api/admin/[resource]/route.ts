import { NextRequest, NextResponse } from "next/server";
import { requireAdmin } from "@/lib/admin";
import {
  AdminError, listActivity, listComments, listHires, listLog, listOrders, listPosts, listStories, listUsers, overview, revenue,
} from "@/lib/adminData";

export const dynamic = "force-dynamic";

// GET /api/admin/{overview|users|posts|comments|stories|hires|orders|revenue|activity|log}?q=&page=&kind=&status=&days=&period=
// Admins only — everyone else gets a 404.
export async function GET(req: NextRequest, { params }: { params: Promise<{ resource: string }> }) {
  const gate = await requireAdmin();
  if (gate.error) return gate.error;

  const { resource } = await params;
  const sp = req.nextUrl.searchParams;
  const q = sp.get("q");
  const page = Math.max(0, parseInt(sp.get("page") ?? "0", 10) || 0);

  try {
    switch (resource) {
      case "overview": return NextResponse.json(await overview(Number(sp.get("days")) || 30));
      case "users":    return NextResponse.json(await listUsers(q, page));
      case "posts":    return NextResponse.json(await listPosts(q, page, sp.get("kind")));
      case "comments": return NextResponse.json(await listComments(q, page));
      case "stories":  return NextResponse.json(await listStories(page));
      case "hires":    return NextResponse.json(await listHires(q, page, sp.get("status")));
      case "orders":   return NextResponse.json(await listOrders(q, page, sp.get("status")));
      case "revenue":  return NextResponse.json(await revenue());
      case "activity": return NextResponse.json(await listActivity(q, page, sp.get("kind"), sp.get("period")));
      case "log":      return NextResponse.json(await listLog(page));
      default:         return NextResponse.json({ error: "Not found" }, { status: 404 });
    }
  } catch (e) {
    if (e instanceof AdminError) return NextResponse.json({ error: e.message }, { status: e.status });
    console.error(`[admin/${resource}]`, e);
    return NextResponse.json({ error: "Something went wrong loading this." }, { status: 500 });
  }
}
