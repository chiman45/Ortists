// Server-only: books a Shiprocket shipment for every artwork in a paid order.
// Called after payment is confirmed (by the buyer's browser and by the Razorpay
// webhook). Safe to call more than once: each order row is booked only once.
import crypto from "crypto";
import { clerkClient } from "@clerk/nextjs/server";
import { adminDb } from "@/utils/supabase/admin";
import { parcelFor } from "@/lib/parcel";
import {
  addPickupLocation, assignAwb, checkServiceability, createOrder, generatePickup, listPickupLocations,
} from "@/lib/shiprocket";

interface OrderRow {
  id: string; seller_clerk_id: string | null; post_id: string | null; item_title: string | null;
  item_paise: number | null; shipping_paise: number | null; amount_paise: number; buyer_clerk_id: string;
  shipping_name: string | null; shipping_phone: string | null; shipping_address: string | null;
  shipping_city: string | null; shipping_state: string | null; shipping_pincode: string | null;
  shipping_country: string | null; created_at: string;
}

const tenDigits = (phone: string | null) => (phone ?? "").replace(/\D/g, "").slice(-10);

async function emailOf(clerkId: string): Promise<string> {
  try {
    const user = await (await clerkClient()).users.getUser(clerkId);
    return user.primaryEmailAddress?.emailAddress ?? user.emailAddresses[0]?.emailAddress ?? "";
  } catch {
    return "";
  }
}

/** "YYYY-MM-DD HH:mm" in India time, as Shiprocket expects. */
function shiprocketDate(iso: string): string {
  const d = new Date(new Date(iso).getTime() + 330 * 60 * 1000);
  return d.toISOString().slice(0, 16).replace("T", " ");
}

/**
 * The artist's default address, saved as a pickup address in Shiprocket
 * (added the first time it is needed). Returns its nickname, or throws.
 */
async function pickupFor(sellerId: string, known: Set<string>): Promise<{ nickname: string; pincode: string }> {
  const { data: addr } = await adminDb
    .from("address_book")
    .select("id, name, phone, address_line, city, state, pincode, country")
    .eq("clerk_id", sellerId)
    .order("is_default", { ascending: false })
    .order("created_at", { ascending: false })
    .limit(1)
    .maybeSingle();
  if (!addr) throw new Error(`artist ${sellerId} has no saved address to collect from`);

  // A new nickname per address version, so an edited address is added again
  const fingerprint = [addr.id, addr.address_line, addr.city, addr.pincode, addr.phone].join("|");
  const nickname = `ORT${crypto.createHash("sha1").update(fingerprint).digest("hex").slice(0, 10)}`;
  if (known.has(nickname)) return { nickname, pincode: addr.pincode };

  await addPickupLocation({
    pickup_location: nickname,
    name:     addr.name,
    email:    (await emailOf(sellerId)) || process.env.SHIPROCKET_EMAIL || "",
    phone:    tenDigits(addr.phone),
    address:  addr.address_line,
    city:     addr.city,
    state:    addr.state,
    country:  addr.country || "India",
    pin_code: addr.pincode,
  });
  known.add(nickname);
  return { nickname, pincode: addr.pincode };
}

/** Listing size text for each artwork, used to size its parcel. */
async function dimensionsOf(postIds: string[]): Promise<Map<string, string | null>> {
  const out = new Map<string, string | null>();
  if (!postIds.length) return out;
  const { data } = await adminDb.from("posts").select("id, description").in("id", postIds);
  for (const p of data ?? []) {
    let dims: string | null = null;
    try { dims = JSON.parse(p.description ?? "")._dimensions || null; } catch { /* plain text */ }
    out.set(p.id, dims);
  }
  return out;
}

/**
 * Picks the cheapest courier for this parcel, gets the AWB (tracking number)
 * and books the pickup. Problems are logged; the order stays booked in
 * Shiprocket so it can be shipped from the dashboard instead.
 */
async function dispatch(orderId: string, shipmentId: number, pickupPin: string, deliveryPin: string, weight: number) {
  let awb: { awb_code: string; courier_name: string | null };
  try {
    const best = await checkServiceability({ pickup_postcode: pickupPin, delivery_postcode: deliveryPin, weight })
      .catch(() => null);
    awb = await assignAwb(shipmentId, best?.courier_id);
  } catch (e) {
    console.error(`[shipping] order ${orderId}: courier not assigned (ship it from the Shiprocket dashboard):`,
      e instanceof Error ? e.message : e);
    return;
  }

  await adminDb.from("orders").update({
    awb_code:     awb.awb_code,
    courier_name: awb.courier_name,
    tracking_url: `https://shiprocket.co/tracking/${encodeURIComponent(awb.awb_code)}`,
  }).eq("id", orderId);

  try {
    await generatePickup(shipmentId);
  } catch (e) {
    console.error(`[shipping] order ${orderId}: pickup not booked (request it from the Shiprocket dashboard):`,
      e instanceof Error ? e.message : e);
  }
}

/** Books shipments for this Razorpay order's paid artworks that are not booked yet. */
export async function shipPaidOrders(razorpayOrderId: string): Promise<void> {
  // Claim the rows first (paid → processing) so a second caller can't book them again
  const { data: rows, error } = await adminDb
    .from("orders")
    .update({ status: "processing" })
    .eq("razorpay_order_id", razorpayOrderId)
    .eq("status", "paid")
    .is("shiprocket_order_id", null)
    .select("*");
  if (error) { console.error("[shipping] could not claim orders:", error.message); return; }
  if (!rows?.length) return;

  let known: Set<string>;
  try {
    known = new Set(await listPickupLocations());
  } catch (e) {
    console.error("[shipping] Shiprocket unavailable:", e instanceof Error ? e.message : e);
    await adminDb.from("orders").update({ status: "paid" }).in("id", rows.map(r => r.id));
    return;
  }

  const buyerEmail = await emailOf((rows[0] as OrderRow).buyer_clerk_id);
  const dims = await dimensionsOf((rows as OrderRow[]).map(r => r.post_id).filter((id): id is string => !!id));

  for (const r of rows as OrderRow[]) {
    let booked: { shipmentId: number; pickupPin: string; weight: number } | null = null;
    try {
      if (!r.seller_clerk_id) throw new Error("order has no artist");
      const pickup = await pickupFor(r.seller_clerk_id, known);
      const { length, breadth, height, weight } = parcelFor(r.post_id ? dims.get(r.post_id) : null);
      const itemRupees = (r.item_paise ?? r.amount_paise - (r.shipping_paise ?? 0)) / 100;
      const shipRupees = (r.shipping_paise ?? 0) / 100;

      const result = await createOrder({
        order_id:        r.id,
        order_date:      shiprocketDate(r.created_at),
        pickup_location: pickup.nickname,
        billing_customer_name: r.shipping_name ?? "Customer",
        billing_address: r.shipping_address ?? "",
        billing_city:    r.shipping_city ?? "",
        billing_pincode: r.shipping_pincode ?? "",
        billing_state:   r.shipping_state ?? "",
        billing_country: r.shipping_country || "India",
        billing_email:   buyerEmail || process.env.SHIPROCKET_EMAIL || "",
        billing_phone:   tenDigits(r.shipping_phone),
        shipping_is_billing: true,
        order_items: [{
          name:          r.item_title || "Artwork",
          sku:           r.post_id ?? r.id,
          units:         1,
          selling_price: itemRupees,
        }],
        payment_method:   "Prepaid",
        shipping_charges: shipRupees,
        sub_total:        itemRupees,
        length, breadth, height, weight,
      });

      await adminDb.from("orders").update({
        shiprocket_order_id:    result.order_id,
        shiprocket_shipment_id: result.shipment_id,
        awb_code:               result.awb_code || null,
        courier_name:           result.courier_name || null,
      }).eq("id", r.id);
      if (!result.awb_code) booked = { shipmentId: result.shipment_id, pickupPin: pickup.pincode, weight };
    } catch (e) {
      // Leave it as "paid" so the next confirmation (or a person) can retry it
      console.error(`[shipping] could not book order ${r.id}:`, e instanceof Error ? e.message : e);
      await adminDb.from("orders").update({ status: "paid" }).eq("id", r.id);
    }

    // Order is in Shiprocket: now get a courier to collect it
    if (booked && r.shipping_pincode) {
      await dispatch(r.id, booked.shipmentId, booked.pickupPin, r.shipping_pincode, booked.weight);
    }
  }
}
