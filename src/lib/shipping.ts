// Server-only: books a Shiprocket shipment for every artwork in a paid order.
// Called after payment is confirmed (by the buyer's browser and by the Razorpay
// webhook). Safe to call more than once: each order row is booked only once.
import crypto from "crypto";
import { clerkClient } from "@clerk/nextjs/server";
import { adminDb } from "@/utils/supabase/admin";
import { DEFAULT_WEIGHT_KG } from "@/lib/checkout";
import { addPickupLocation, createOrder, listPickupLocations } from "@/lib/shiprocket";

/** Packed parcel size (cm) assumed for one artwork until listings carry their own. */
const PARCEL = { length: 40, breadth: 5, height: 40 };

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
async function pickupFor(sellerId: string, known: Set<string>): Promise<string> {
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
  if (known.has(nickname)) return nickname;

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
  return nickname;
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

  for (const r of rows as OrderRow[]) {
    try {
      if (!r.seller_clerk_id) throw new Error("order has no artist");
      const pickup = await pickupFor(r.seller_clerk_id, known);
      const itemRupees = (r.item_paise ?? r.amount_paise - (r.shipping_paise ?? 0)) / 100;
      const shipRupees = (r.shipping_paise ?? 0) / 100;

      const result = await createOrder({
        order_id:        r.id,
        order_date:      shiprocketDate(r.created_at),
        pickup_location: pickup,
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
        ...PARCEL,
        weight: DEFAULT_WEIGHT_KG,
      });

      await adminDb.from("orders").update({
        shiprocket_order_id:    result.order_id,
        shiprocket_shipment_id: result.shipment_id,
        awb_code:               result.awb_code || null,
        courier_name:           result.courier_name || null,
      }).eq("id", r.id);
    } catch (e) {
      // Leave it as "paid" so the next confirmation (or a person) can retry it
      console.error(`[shipping] could not book order ${r.id}:`, e instanceof Error ? e.message : e);
      await adminDb.from("orders").update({ status: "paid" }).eq("id", r.id);
    }
  }
}
