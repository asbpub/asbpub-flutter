-- 41 - send the new-member notice only after the address is confirmed
--
-- 14 fired this from AFTER INSERT on auth.users. Supabase writes that row
-- when the address is first submitted, before the eight-digit code is
-- verified. The notice now waits for the null -> non-null transition of
-- email_confirmed_at. notify_new_member() is unchanged, so the live hook
-- secret stays where it is. The current OTP flow confirms by UPDATE; with
-- autoconfirm there is no UPDATE, so this trigger stays silent.

DROP TRIGGER IF EXISTS on_auth_user_created_notify ON auth.users;
DROP TRIGGER IF EXISTS on_auth_user_confirmed_notify ON auth.users;

CREATE TRIGGER on_auth_user_confirmed_notify
  AFTER UPDATE OF email_confirmed_at ON auth.users
  FOR EACH ROW
  WHEN (OLD.email_confirmed_at IS NULL AND NEW.email_confirmed_at IS NOT NULL)
  EXECUTE FUNCTION public.notify_new_member();
