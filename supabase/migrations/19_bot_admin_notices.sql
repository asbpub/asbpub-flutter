-- ============================================================================
-- 19 - bot_admin_notices
-- صندوق پستِ ربات برای خبرهای مدیریتی.
--
-- دو اتفاق باید به دست خودمان برسد، نه در سکوت:
--   ۱) کسی حسابش را حذف کرد
--   ۲) کسی نامش را عوض کرد
--
-- این مایگریشن فقط «صندوق» را می‌سازد و تریگرها آن را پُر می‌کنند. وُرکر
-- (forms.asbpub.workers.dev) که ربات تلگرام را می‌راند، هر بار که آمد:
--
--       SELECT id, kind, email, old_name, new_name, created_at
--       FROM public.bot_admin_notices
--       WHERE sent_at IS NULL
--       ORDER BY created_at;
--
-- و بعد از فرستادن پیام به چت ادمین:
--
--       UPDATE public.bot_admin_notices SET sent_at = now()
--       WHERE id = ANY($1);
--
-- هیچ سیاست RLS‌ای روی جدول نیست: فقط وُرکر (با سرویس‌رول) و postgres.
-- ============================================================================

CREATE TABLE IF NOT EXISTS public.bot_admin_notices (
    id         BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    kind       TEXT NOT NULL CHECK (kind IN ('account_deleted', 'name_changed')),
    email      TEXT,
    old_name   TEXT,
    new_name   TEXT,
    created_at TIMESTAMPTZ DEFAULT now() NOT NULL,
    sent_at    TIMESTAMPTZ
);

ALTER TABLE public.bot_admin_notices ENABLE ROW LEVEL SECURITY;
-- بدون سیاست: هیچ‌کس از کلاینت چیزی نمی‌بیند و نمی‌نویسد.

-- -----------------------------------------------------------------------------
-- ۱) حذف حساب — روی auth.users
--    حذف از طریق delete_own_account() یا هر مسیر دیگری، این‌جا خبر می‌شود.
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.notify_admin_user_removed()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
    INSERT INTO public.bot_admin_notices (kind, email, old_name)
    VALUES (
        'account_deleted',
        COALESCE(OLD.email, ''),
        COALESCE(OLD.raw_user_meta_data ->> 'full_name', '')
    );
    RETURN OLD;
END;
$$;

DROP TRIGGER IF EXISTS on_auth_user_removed ON auth.users;
CREATE TRIGGER on_auth_user_removed
AFTER DELETE ON auth.users
FOR EACH ROW EXECUTE FUNCTION public.notify_admin_user_removed();

-- -----------------------------------------------------------------------------
-- ۲) تغییر نام — روی متادیتای auth.users (جایی که فرم پروفایل می‌نویسد)
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.notify_admin_name_changed()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
    IF COALESCE(OLD.raw_user_meta_data ->> 'full_name', '')
       IS DISTINCT FROM COALESCE(NEW.raw_user_meta_data ->> 'full_name', '') THEN
        INSERT INTO public.bot_admin_notices (kind, email, old_name, new_name)
        VALUES (
            'name_changed',
            COALESCE(NEW.email, ''),
            OLD.raw_user_meta_data ->> 'full_name',
            NEW.raw_user_meta_data ->> 'full_name'
        );
    END IF;
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS on_auth_name_changed ON auth.users;
CREATE TRIGGER on_auth_name_changed
AFTER UPDATE ON auth.users
FOR EACH ROW
EXECUTE FUNCTION public.notify_admin_name_changed();

-- -----------------------------------------------------------------------------
-- ۳) تغییر نام روی profiles (اگر روزی نام از همان‌جا بیاید)
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.notify_admin_profile_name_changed()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
    INSERT INTO public.bot_admin_notices (kind, email, old_name, new_name)
    VALUES (
        'name_changed',
        '',
        OLD.full_name,
        NEW.full_name
    );
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS on_profile_name_changed ON public.profiles;
CREATE TRIGGER on_profile_name_changed
AFTER UPDATE OF full_name ON public.profiles
FOR EACH ROW
WHEN (OLD.full_name IS DISTINCT FROM NEW.full_name)
EXECUTE FUNCTION public.notify_admin_profile_name_changed();
