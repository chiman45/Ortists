-- What Ortists has paid to artists: one row per order that has been paid out.
-- Money is sent by bank/UPI outside the site; the admin console records it here.
-- Written and read only by the server (service role); no public access.
CREATE TABLE IF NOT EXISTS artist_payouts (
  id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  order_id        UUID NOT NULL UNIQUE REFERENCES orders(id) ON DELETE RESTRICT,  -- an order can't be paid out twice
  artist_clerk_id TEXT NOT NULL,
  amount_paise    INTEGER NOT NULL CHECK (amount_paise > 0),  -- the artist's share when it was paid
  reference       TEXT,                                       -- bank UTR / UPI reference
  admin_id        TEXT NOT NULL,
  paid_at         TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS artist_payouts_artist_idx ON artist_payouts (artist_clerk_id, paid_at DESC);

ALTER TABLE artist_payouts ENABLE ROW LEVEL SECURITY;
