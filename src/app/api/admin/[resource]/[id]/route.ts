import { NextRequest, NextResponse } from "next/server";
import { requireAdmin } from "@/lib/admin";
import {
  AdminError, commentAction, hireAction, orderAction, payoutAction, postAction, storyAction, userAction,
} from "@/lib/adminData";

// POST /api/admin/{users|posts|comments|stories|hires|orders|payouts}/{id}
//   { action, value?, reason? }
// Admins only — everyone else gets a 404. Every action is written to the audit log.
export async function POST(req: NextRequest, { params }: { params: Promise<{ resource: string; id: string }> }) {
  const gate = await requireAdmin();
  if (gate.error) return gate.error;
  const admin = gate.admin;

  const { resource, id } = await params;
  const body = await req.json().catch(() => ({})) as { action?: unknown; value?: unknown; reason?: unknown };
  const action = typeof body.action === "string" ? body.action : "";
  const value  = typeof body.value  === "string" ? body.value  : null;
  const reason = typeof body.reason === "string" && body.reason.trim() ? body.reason.trim().slice(0, 500) : null;
  if (!id || !action) return NextResponse.json({ error: "Missing action." }, { status: 400 });

  try {
    switch (resource) {
      case "users":    return NextResponse.json(await userAction(admin, id, action, reason));
      case "posts":    return NextResponse.json(await postAction(admin, id, action, reason));
      case "comments": return NextResponse.json(await commentAction(admin, id, action));
      case "stories":  return NextResponse.json(await storyAction(admin, id, action));
      case "hires":    return NextResponse.json(await hireAction(admin, id, action, value));
      case "orders":   return NextResponse.json(await orderAction(admin, id, action, value));
      case "payouts":  return NextResponse.json(await payoutAction(admin, id, action, value, reason));
      default:         return NextResponse.json({ error: "Not found" }, { status: 404 });
    }
  } catch (e) {
    if (e instanceof AdminError) return NextResponse.json({ error: e.message }, { status: e.status });
    console.error(`[admin/${resource}/${id}] ${action}`, e);
    return NextResponse.json({ error: "That action failed. Please try again." }, { status: 500 });
  }
}
