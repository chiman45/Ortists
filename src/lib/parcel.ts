// Works out the packed parcel for one artwork from the size the artist wrote
// on the listing ("24 x 36 in", "40×60 cm", "A3"…). Used both for the delivery
// charge shown at checkout and for the shipment booked with the courier, so
// the buyer is charged for the same parcel the courier bills us for.
import { parseDimensions } from "@/lib/dimensions";

export interface Parcel {
  length:  number; // cm
  breadth: number; // cm
  height:  number; // cm (box thickness)
  /** Weight the courier bills: the larger of actual and volumetric weight, kg. */
  weight:  number;
  /** False when the listing size couldn't be read and the default box was used. */
  fromListing: boolean;
}

/** Box used when the listing has no readable size. */
const DEFAULT_PARCEL: Parcel = { length: 40, breadth: 40, height: 5, weight: 1, fromListing: false };

const PACKING_CM   = 5;     // padding on every side (corner guards, bubble wrap)
const THICKNESS_CM = 8;     // canvas / frame depth + padding
const BASE_KG      = 0.5;   // box, wrap and backing board
const KG_PER_M2    = 4;     // stretched canvas / framed work, roughly
const VOLUMETRIC_DIVISOR = 5000; // courier standard: L × B × H (cm) ÷ 5000 = kg

/** Couriers bill in 0.5 kg steps. */
const roundUpHalfKg = (kg: number) => Math.max(0.5, Math.ceil(kg * 2) / 2);

export function parcelFor(dimensions: string | null | undefined): Parcel {
  const size = parseDimensions(dimensions);
  if (!size) return DEFAULT_PARCEL;

  const long  = Math.max(size.widthCm, size.heightCm);
  const short = Math.min(size.widthCm, size.heightCm);
  const length  = Math.ceil(long  + PACKING_CM * 2);
  const breadth = Math.ceil(short + PACKING_CM * 2);
  const height  = THICKNESS_CM;

  const actualKg     = BASE_KG + (long * short / 10_000) * KG_PER_M2;
  const volumetricKg = (length * breadth * height) / VOLUMETRIC_DIVISOR;

  return { length, breadth, height, weight: roundUpHalfKg(Math.max(actualKg, volumetricKg)), fromListing: true };
}
