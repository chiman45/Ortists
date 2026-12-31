// Server-only: removing a user's content or their whole account.
// Used by the admin console and by "Delete account" in Settings (web + app).
import { clerkClient } from "@clerk/nextjs/server";
import { adminDb } from "@/utils/supabase/admin";

/** One post and everything that hangs off it. */
export async function removePost(id: string) {
  await Promise.all([
    adminDb.from("likes").delete().eq("post_id", id),
    adminDb.from("saves").delete().eq("post_id", id),
    adminDb.from("user_interactions").delete().eq("post_id", id),
    adminDb.from("comments").delete().eq("post_id", id),
    adminDb.from("cart_items").delete().eq("post_id", id),
  ]);
  const { error } = await adminDb.from("posts").delete().eq("id", id);
  if (error) throw new Error(error.message);
}

/** Everything the user published: posts, comments, stories. Returns how many posts went. */
export async function removeUserContent(clerkId: string): Promise<number> {
  const { data: posts } = await adminDb.from("posts").select("id").eq("user_id", clerkId);
  for (const p of posts ?? []) await removePost(p.id);
  const { data: commented } = await adminDb.from("comments").select("post_id").eq("user_id", clerkId);
  await Promise.all([
    adminDb.from("comments").delete().eq("user_id", clerkId),
    adminDb.from("stories").delete().eq("user_id", clerkId),
  ]);
  // Keep the comment counts on other people's posts right
  for (const postId of new Set((commented ?? []).map(c => c.post_id))) {
    const { count } = await adminDb.from("comments").select("id", { count: "exact", head: true }).eq("post_id", postId);
    await adminDb.from("posts").update({ comments_count: count ?? 0 }).eq("id", postId);
  }
  return posts?.length ?? 0;
}

/**
 * Deletes the account: content, personal data, the profile, then the Clerk login.
 * Orders and hire requests stay as records (the other side still needs them).
 * Throws if Clerk refuses; the data is already gone by then.
 */
export async function deleteAccount(clerkId: string): Promise<{ posts: number }> {
  const posts = await removeUserContent(clerkId);
  await Promise.all([
    adminDb.from("likes").delete().eq("user_id", clerkId),
    adminDb.from("saves").delete().eq("user_id", clerkId),
    adminDb.from("user_interactions").delete().eq("user_id", clerkId),
    adminDb.from("follows").delete().eq("follower_id", clerkId),
    adminDb.from("follows").delete().eq("following_id", clerkId),
    adminDb.from("artwork_ratings").delete().eq("user_id", clerkId),
    adminDb.from("cart_items").delete().eq("clerk_id", clerkId),
    adminDb.from("address_book").delete().eq("clerk_id", clerkId),
    adminDb.from("device_tokens").delete().eq("user_id", clerkId),
    adminDb.from("notifications").delete().eq("user_id", clerkId),
  ]);
  await adminDb.from("profiles").delete().eq("clerk_id", clerkId);
  try {
    const clerk = await clerkClient();
    await clerk.users.deleteUser(clerkId);
  } catch (e) {
    // Already gone from Clerk is fine; anything else is reported
    const msg = e instanceof Error ? e.message : String(e);
    if (!/not.?found|404/i.test(msg)) throw new Error(`Data removed, but the login could not be deleted: ${msg}`);
  }
  return { posts };
}
