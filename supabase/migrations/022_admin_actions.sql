-- Audit log for the admin console: every moderation action is recorded here.
-- Written and read only by the server (service role); no public access.
CREATE TABLE IF NOT EXISTS admin_actions (
  id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  admin_id    TEXT NOT NULL,            -- Clerk id of the admin who acted
  admin_name  TEXT,
  action      TEXT NOT NULL,            -- e.g. delete_post, ban_user, order_status
  target_type TEXT NOT NULL,            -- user | post | comment | story | hire | order
  target_id   TEXT NOT NULL,
  summary     TEXT,                     -- human-readable line shown in the log
  details     JSONB NOT NULL DEFAULT '{}'::jsonb,
  created_at  TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS admin_actions_created_idx ON admin_actions (created_at DESC);
CREATE INDEX IF NOT EXISTS admin_actions_target_idx  ON admin_actions (target_type, target_id);

ALTER TABLE admin_actions ENABLE ROW LEVEL SECURITY;
