-- =============================================================================
-- ۲۱ — دسترسی کامل برای خودت و همکارت
--
-- چرا این فایل لازم شد:
--
-- در این سیستم تنها چیزی که قفل یک اثر را باز می‌کند، یک سطر در جدول
-- entitlements است. دو نگهبان پشت سر هم این را می‌پرسند:
--
--   ۱. ورکر، پیش از هر چیز، با کلید سرویس نگاه می‌کند سطری هست یا نه.
--   ۲. بعد سیاست RLS سوپابیس همان را دوباره می‌پرسد.
--
-- یعنی هیچ راه میان‌بری وجود ندارد. حتی اگر سیاست RLS را باز کنی، نگهبان اول
-- جلویت را می‌گیرد. پس «دسترسی به همه‌چیز» در عمل یعنی: برای هر اثر پولی یک
-- سطر entitlements با نوع 'admin'.
--
-- کارِ این فایل این است که آن سطرها را خودکار بسازد، تا مجبور نباشی هر بار
-- که اثر تازه‌ای منتشر می‌کنی یادت باشد دوباره دستی چیزی بزنی.
--
-- بی‌خطر است: هیچ سطری را پاک نمی‌کند و هر چند بار بخواهی می‌شود اجرایش کرد.
-- =============================================================================


-- -----------------------------------------------------------------------------
-- الف) دفترِ کسانی که به همه‌چیز دسترسی دارند
--
-- خالی ساخته می‌شود. هیچ سیاستی برایش نمی‌نویسیم، یعنی از مرورگر هیچ‌کس حتی
-- نمی‌تواند ببیند این جدول چند سطر دارد. فقط از پنل سوپابیس و کلید سرویس
-- دیده می‌شود.
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.site_staff (
    user_id  uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
    note     text,
    added_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.site_staff ENABLE ROW LEVEL SECURITY;


-- -----------------------------------------------------------------------------
-- ب) وقتی کسی به این دفتر اضافه می‌شود، همه‌ی آثار موجود را می‌گیرد
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.tg_staff_begirad_hame()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
    INSERT INTO public.entitlements (user_id, content_slug, access_type)
    SELECT NEW.user_id, p.slug, 'admin'
    FROM public.premium_contents p
    ON CONFLICT (user_id, content_slug) DO NOTHING;
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_staff_begirad_hame ON public.site_staff;
CREATE TRIGGER trg_staff_begirad_hame
    AFTER INSERT ON public.site_staff
    FOR EACH ROW EXECUTE FUNCTION public.tg_staff_begirad_hame();


-- -----------------------------------------------------------------------------
-- ج) وقتی اثر تازه‌ای بالا می‌رود، خودش به همه‌ی این افراد می‌رسد
--
-- build.py هر اثر پولی را با upsert بالا می‌فرستد. بار اول INSERT است و این
-- تریگر می‌زند؛ بارهای بعد UPDATE است و کاری نمی‌کند. یعنی روزی که اثر تازه
-- منتشر می‌کنی، بی‌آن‌که چیزی بزنی، در کتابخانه‌ی خودت و همکارت هست.
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.tg_asar_taze_be_staff()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
    INSERT INTO public.entitlements (user_id, content_slug, access_type)
    SELECT s.user_id, NEW.slug, 'admin'
    FROM public.site_staff s
    ON CONFLICT (user_id, content_slug) DO NOTHING;
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_asar_taze_be_staff ON public.premium_contents;
CREATE TRIGGER trg_asar_taze_be_staff
    AFTER INSERT ON public.premium_contents
    FOR EACH ROW EXECUTE FUNCTION public.tg_asar_taze_be_staff();


-- -----------------------------------------------------------------------------
-- د) یک دکمه‌ی دستی، برای وقتی که می‌خواهی مطمئن شوی چیزی جا نمانده
--
-- اجرایش:   SELECT public.hamsan_kardan_staff();
-- عددی که برمی‌گرداند تعداد سطرهای تازه‌ساخته‌شده است. صفر یعنی همه‌چیز
-- از قبل سر جایش بوده.
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.hamsan_kardan_staff()
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    tedad integer;
BEGIN
    INSERT INTO public.entitlements (user_id, content_slug, access_type)
    SELECT s.user_id, p.slug, 'admin'
    FROM public.site_staff s
    CROSS JOIN public.premium_contents p
    ON CONFLICT (user_id, content_slug) DO NOTHING;

    GET DIAGNOSTICS tedad = ROW_COUNT;
    RETURN tedad;
END;
$$;


-- =============================================================================
-- تا این‌جا فقط ساختار ساخته شد و هنوز هیچ‌کس دسترسی نگرفته.
-- تکه‌های زیر را جدا و آگاهانه بزن.
-- =============================================================================


-- -----------------------------------------------------------------------------
-- تکه‌ی ۱ — افزودن یک نفر به دفتر (نشانی رایانامه را عوض کن)
--
-- همین یک دستور کافی است: تریگر «ب» بلافاصله همه‌ی آثار موجود را به او می‌دهد.
-- -----------------------------------------------------------------------------
-- INSERT INTO public.site_staff (user_id, note)
-- SELECT u.id, 'امیرمحمد'
-- FROM auth.users u
-- WHERE u.email ILIKE 'neshani@example.com'
-- ON CONFLICT (user_id) DO NOTHING;


-- -----------------------------------------------------------------------------
-- تکه‌ی ۲ — دیدن این‌که چه کسانی در دفترند و هر کدام چند اثر دارند
-- -----------------------------------------------------------------------------
-- SELECT u.email,
--        s.note,
--        s.added_at,
--        (SELECT count(*) FROM public.entitlements e
--          WHERE e.user_id = s.user_id AND e.access_type = 'admin') AS tedad_asar,
--        (SELECT count(*) FROM public.premium_contents)              AS koll_asar
-- FROM public.site_staff s
-- JOIN auth.users u ON u.id = s.user_id
-- ORDER BY s.added_at;


-- -----------------------------------------------------------------------------
-- تکه‌ی ۳ — پس گرفتن دسترسی کامل از یک نفر
--
-- دو کار جداست: از دفتر بیرونش می‌آوری، و سطرهای 'admin' اش را برمی‌داری.
-- سطرهای خریدِ واقعیِ او (purchase) و هدیه‌ها (gift) دست نمی‌خورند.
-- -----------------------------------------------------------------------------
-- DELETE FROM public.site_staff
-- WHERE user_id = (SELECT id FROM auth.users WHERE email ILIKE 'neshani@example.com');
--
-- DELETE FROM public.entitlements
-- WHERE access_type = 'admin'
--   AND user_id = (SELECT id FROM auth.users WHERE email ILIKE 'neshani@example.com');


-- -----------------------------------------------------------------------------
-- تکه‌ی ۴ — هدیه دادن فقط یک اثر به یک نفر
--
-- این ربطی به دفتر بالا ندارد و برای منتقد، مترجم، یا یک دوست است.
-- نشانه‌ی اثر را از این‌جا بردار:  SELECT slug FROM public.premium_contents;
-- -----------------------------------------------------------------------------
-- INSERT INTO public.entitlements (user_id, content_slug, access_type)
-- SELECT u.id, 'neshaneye-asar', 'gift'
-- FROM auth.users u
-- WHERE u.email ILIKE 'neshani@example.com'
-- ON CONFLICT (user_id, content_slug) DO NOTHING;


-- -----------------------------------------------------------------------------
-- تکه‌ی ۵ — پس گرفتن یک هدیه
-- -----------------------------------------------------------------------------
-- DELETE FROM public.entitlements
-- WHERE content_slug = 'neshaneye-asar'
--   AND access_type = 'gift'
--   AND user_id = (SELECT id FROM auth.users WHERE email ILIKE 'neshani@example.com');
