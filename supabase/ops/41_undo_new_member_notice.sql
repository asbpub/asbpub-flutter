-- 41 - undo: restore the insert-time new-member notice
--
-- Drops the confirmation trigger and puts back the trigger defined in
-- migration 14: AFTER INSERT ON auth.users.

DROP TRIGGER IF EXISTS on_auth_user_confirmed_notify ON auth.users;

drop trigger if exists on_auth_user_created_notify on auth.users;
create trigger on_auth_user_created_notify
  after insert on auth.users
  for each row execute function public.notify_new_member();
