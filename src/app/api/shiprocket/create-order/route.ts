import { NextResponse } from "next/server";

// Shipments are booked by the server after payment is confirmed (see src/lib/shipping.ts).
// This route used to let any signed-in user book any shipment on the company
// Shiprocket account, so it is closed.
export async function POST() {
  return NextResponse.json({ error: "Shipments are booked automatically after payment." }, { status: 410 });
}
