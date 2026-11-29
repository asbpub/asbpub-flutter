-- Push tables (23, 24) were created after migration 07, which grants the
-- authenticated role table by table. Without these grants every logged-in
-- browser gets 403 reading its own subscription/prefs rows, and the profile
-- switches can never paint their real state. Re-runnable.
GRANT SELECT, INSERT, UPDATE, DELETE ON public.push_subscriptions TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.push_prefs TO authenticated;