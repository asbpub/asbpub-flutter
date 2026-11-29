-- The fourth notification channel: preorders. Every push_prefs row that
-- predates this column treats preorders as on, hence the default true --
-- the same convention the other three columns follow (a missing or default
-- row means the channel is on; only an explicit false blocks).
-- Re-runnable.
ALTER TABLE public.push_prefs
    ADD COLUMN IF NOT EXISTS notify_preorder boolean NOT NULL DEFAULT true;
