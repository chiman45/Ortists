// Who gets what from paid orders. Pure calculations, no database access.
//
// The buyer pays:  artist's price + 30% Ortists fee + delivery.
// The artist is owed their full price once the order is delivered
// (Artist Agreement, sections 4 and 5).
import { artistPriceFrom } from "@/lib/pricing";

export interface RevenueOrder {
  id: string; seller_clerk_id: string | null; item_title: string | null; item_image: string | null;
  item_paise: number | null; shipping_paise: number | null; amount_paise: number; status: string; created_at: string;
}
export interface Payout { order_id: string; artist_clerk_id: string; amount_paise: number; reference: string | null; paid_at: string }

/** due: pay now · waiting: not delivered yet · paid: paid out · recover: refunded after the artist was paid */
export type PayoutState = "due" | "waiting" | "paid" | "recover";

export interface RevenueLine {
  id: string; title: string; image: string | null; status: string; at: string;
  receivedPaise: number; artistPaise: number; feePaise: number; shippingPaise: number;
  state: PayoutState; paidAt: string | null; reference: string | null;
}
export interface RevenueTotals {
  orders: number; receivedPaise: number; artistPaise: number; feePaise: number; shippingPaise: number;
  paidPaise: number; duePaise: number; waitingPaise: number; recoverPaise: number;
}

/** Statuses where the buyer's money is with Ortists. */
export const PAID_STATUSES = ["paid", "processing", "shipped", "delivered"];

/** The artist's share of one order: the price they set, without fee or delivery. */
export function artistSharePaise(o: Pick<RevenueOrder, "item_paise" | "amount_paise" | "shipping_paise">): number {
  const item = o.item_paise ?? o.amount_paise - (o.shipping_paise ?? 0);
  return artistPriceFrom(item / 100) * 100;
}

const zero = (): RevenueTotals => ({
  orders: 0, receivedPaise: 0, artistPaise: 0, feePaise: 0, shippingPaise: 0, paidPaise: 0, duePaise: 0, waitingPaise: 0, recoverPaise: 0,
});

export function revenueByArtist(orders: RevenueOrder[], payouts: Payout[]) {
  const paidOut = new Map(payouts.map(p => [p.order_id, p]));
  const totals = zero();
  const artists = new Map<string, RevenueTotals & { id: string | null; lines: RevenueLine[] }>();

  for (const o of orders) {
    const payout = paidOut.get(o.id);
    const received = PAID_STATUSES.includes(o.status);
    // A refunded order only matters here if the artist had already been paid for it
    if (!received && !(o.status === "refunded" && payout)) continue;

    const artistPaise = payout?.amount_paise ?? artistSharePaise(o);
    const shippingPaise = o.shipping_paise ?? 0;
    const state: PayoutState = payout ? (received ? "paid" : "recover") : o.status === "delivered" ? "due" : "waiting";
    const line: RevenueLine = {
      id: o.id, title: o.item_title ?? "Artwork", image: o.item_image, status: o.status, at: o.created_at,
      receivedPaise: received ? o.amount_paise : 0, artistPaise, shippingPaise: received ? shippingPaise : 0,
      feePaise: received ? o.amount_paise - shippingPaise - artistPaise : 0,
      state, paidAt: payout?.paid_at ?? null, reference: payout?.reference ?? null,
    };

    const key = o.seller_clerk_id ?? "";
    if (!artists.has(key)) artists.set(key, { id: o.seller_clerk_id, lines: [], ...zero() });
    const artist = artists.get(key)!;
    artist.lines.push(line);
    for (const t of [totals, artist]) {
      if (received) {
        t.orders += 1;
        t.receivedPaise += line.receivedPaise;
        t.artistPaise += artistPaise;
        t.feePaise += line.feePaise;
        t.shippingPaise += line.shippingPaise;
      }
      if (payout) t.paidPaise += artistPaise;
      if (state === "due") t.duePaise += artistPaise;
      if (state === "waiting") t.waitingPaise += artistPaise;
      if (state === "recover") t.recoverPaise += artistPaise;
    }
  }

  return {
    totals,
    artists: [...artists.values()].sort((a, b) => b.duePaise - a.duePaise || b.waitingPaise - a.waitingPaise || b.artistPaise - a.artistPaise),
  };
}
