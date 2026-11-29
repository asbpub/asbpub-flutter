-- =============================================================================
-- ۳۲ — دسترسی مستقیم پدیدآورندگان به آثار خود
--
-- پیش‌نیاز: فایل ۳۱_enum_creator.sql باید یک‌بار اجرا و کامیت شده باشد.
-- مقدار 'creator' در آن فایل اضافه می‌شود، چون PostgreSQL اجازه نمی‌دهد
-- مقدار تازه‌ی یک enum در همان تراکنشی مصرف شود که ساخته شده‌است — و سیاست
-- RLS بخش «ط» همین مقدار را در فهرست دسترسی‌های مجاز می‌گیرد.
--
-- هدف این فایل:
-- دسترسی به متن کامل هر اثر پولی از طریق ثبت یک رکورد در جدول entitlements
-- فراهم می‌شود. پیش از این، نویسندگان و مترجمان نیز برای مشاهده‌ی متن کامل
-- اثر خود در وبگاه ناچار به خرید آن بودند؛ در حالی که پدیدآورنده برای بازبینی
-- متن یا پاسخ‌گویی به دیدگاه‌های خوانندگان به دسترسی کامل نیاز دارد.
--
-- راهکار این فایل بر پایه‌ی الگوی فایل ۲۱ (دسترسی مدیران نشر) طراحی شده‌است:
-- نگهداری فهرست حساب‌های تأییدشده‌ی پدیدآورندگان در یک جدول اختصاصی و ایجاد
-- خودکار رکوردهای دسترسی به کمک تریگرها.
--
-- نکته‌ی امنیتی:
-- تطبیق نام پدیدآورنده با نام نمایشی کاربر در user_metadata عمداً کنار گذاشته
-- شد؛ زیرا کاربر می‌تواند نام نمایشی خود را در پروفایل تغییر دهد و با درج نام
-- نویسنده یا مترجم، به متن اثر دسترسی رایگان پیدا کند. در این ساختار، اتصال
-- حساب کاربری به نام پدیدآورنده صرفاً توسط ناشر انجام می‌گیرد.
--
-- اجرای این اسکریپت کاملاً ایمن است، به رکوردهای خرید، هدیه یا اشتراک آسیبی
-- نمی‌زند و اجرای چندباره‌ی آن خطایی ایجاد نمی‌کند.
-- =============================================================================


-- -----------------------------------------------------------------------------
-- الف) مقدار 'creator' — در فایل ۳۱_add شده، این‌جا تکرار نمی‌شود
--
-- جای این دستور فایل ۳۱_enum_creator.sql است. اگر مستقیم همین فایل را اجرا
-- کردی و خطای 55P04 گرفتی، یعنی آن فایل هنوز اجرا و کامیت نشده‌است.
-- -----------------------------------------------------------------------------


-- -----------------------------------------------------------------------------
-- ب) جدول حساب‌های پدیدآورندگان (creator_accounts)
--
-- این جدول با RLS فعال و بدون سیاست عمومی ساخته می‌شود تا از سمت مرورگر قابل
-- مشاهده نباشد. قید UNIQUE روی ستون creator_name تضمین می‌کند که هر نام
-- پدیدآورنده تنها به یک حساب کاربری متصل شود.
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.creator_accounts (
    user_id      uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
    creator_name text NOT NULL UNIQUE,
    note         text,
    added_at     timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.creator_accounts ENABLE ROW LEVEL SECURITY;


-- -----------------------------------------------------------------------------
-- ج) توابع کمکی برای یکسان‌سازی و تطبیق نام‌ها
--
-- در فرانت‌متر آثار، فیلد نویسنده یا مترجم ممکن است شامل یک نام یا چند نام
-- جداشده با ویرگول باشد. تابع norm_name نیم‌فاصله‌ها و فاصله‌های اضافه را
-- یکسان می‌کند و تابع name_dar_rol بررسی می‌کند که آیا نام پدیدآورنده دقیقاً
-- در فهرست پدیدآورندگان اثر حضور دارد یا خیر (تطبیق کامل نام، نه تطبیق بخشی).
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.norm_name(t text)
RETURNS text
LANGUAGE sql IMMUTABLE
AS $$
    SELECT lower(trim(regexp_replace(
        replace(replace(coalesce(t, ''), chr(8204), ' '), chr(160), ' '),
        '\s+', ' ', 'g')))
$$;

CREATE OR REPLACE FUNCTION public.name_dar_rol(nam text, koll text)
RETURNS boolean
LANGUAGE sql IMMUTABLE
AS $$
    SELECT coalesce(nam, '') <> '' AND coalesce(koll, '') <> '' AND EXISTS (
        SELECT 1
        FROM unnest(string_to_array(
            replace(replace(public.norm_name(koll), '،', ','), ';', ','), ','
        )) AS part
        WHERE public.norm_name(part) = public.norm_name(nam)
    )
$$;


-- -----------------------------------------------------------------------------
-- د) اعطای خودکار دسترسی هنگام ثبت یا ویرایش پدیدآورنده
--
-- با افزودن یک پدیدآورنده به جدول creator_accounts (یا اصلاح نام او)، دسترسی
-- تمامی آثار پولی مرتبط با نام او ایجاد می‌شود. در صورت ویرایش نام، دسترسی‌های
-- مربوط به نام قبلی پاک می‌شوند. رکوردهای خرید، هدیه و اشتراک تغییر نمی‌کنند و
-- تنها رکوردهای 'admin' به 'creator' تبدیل می‌شوند تا نشان «اثر شما» نمایش
-- داده شود.
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.tg_creator_asar_begirad()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
    DELETE FROM public.entitlements e
    WHERE e.user_id = NEW.user_id
      AND e.access_type = 'creator'
      AND NOT EXISTS (
          SELECT 1
          FROM public.premium_contents p
          JOIN public.work_creators w ON w.slug = p.slug
          WHERE p.slug = e.content_slug
            AND (public.name_dar_rol(NEW.creator_name, w.author)
                 OR public.name_dar_rol(NEW.creator_name, w.translator))
      );

    INSERT INTO public.entitlements (user_id, content_slug, access_type)
    SELECT NEW.user_id, p.slug, 'creator'
    FROM public.premium_contents p
    JOIN public.work_creators w ON w.slug = p.slug
    WHERE public.name_dar_rol(NEW.creator_name, w.author)
       OR public.name_dar_rol(NEW.creator_name, w.translator)
    ON CONFLICT (user_id, content_slug) DO UPDATE
    SET access_type = 'creator'
    WHERE public.entitlements.access_type = 'admin';

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_creator_asar_begirad ON public.creator_accounts;
CREATE TRIGGER trg_creator_asar_begirad
    AFTER INSERT OR UPDATE ON public.creator_accounts
    FOR EACH ROW EXECUTE FUNCTION public.tg_creator_asar_begirad();


-- -----------------------------------------------------------------------------
-- ه) لغو دسترسی پدیدآورنده در صورت حذف از جدول
--
-- با حذف یک ردیف از جدول creator_accounts، تنها رکوردهای دارای نوع دسترسی
-- 'creator' حذف می‌شوند و خریدهای شخصی یا هدیه‌های احتمالی کاربر باقی می‌مانند.
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.tg_creator_dastresi_bargasht()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
    DELETE FROM public.entitlements
    WHERE user_id = OLD.user_id
      AND access_type = 'creator';
    RETURN OLD;
END;
$$;

DROP TRIGGER IF EXISTS trg_creator_dastresi_bargasht ON public.creator_accounts;
CREATE TRIGGER trg_creator_dastresi_bargasht
    AFTER DELETE ON public.creator_accounts
    FOR EACH ROW EXECUTE FUNCTION public.tg_creator_dastresi_bargasht();


-- -----------------------------------------------------------------------------
-- و) همگام‌سازی دسترسی‌ها هنگام ثبت یا ویرایش اثر در work_creators
--
-- اسکریپت build.py اطلاعات پدیدآورندگان آثار را با upsert در جدول work_creators
-- ثبت می‌کند. این تریگر با هر بار درج یا ویرایش اثر، دسترسی پدیدآورندگان مرتبط
-- را به‌روزرسانی می‌کند.
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.tg_asar_be_creator_ha()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
    DELETE FROM public.entitlements e
    WHERE e.content_slug = NEW.slug
      AND e.access_type = 'creator'
      AND NOT EXISTS (
          SELECT 1 FROM public.creator_accounts c
          WHERE public.name_dar_rol(c.creator_name, NEW.author)
             OR public.name_dar_rol(c.creator_name, NEW.translator)
      );

    INSERT INTO public.entitlements (user_id, content_slug, access_type)
    SELECT c.user_id, NEW.slug, 'creator'
    FROM public.creator_accounts c
    WHERE public.name_dar_rol(c.creator_name, NEW.author)
       OR public.name_dar_rol(c.creator_name, NEW.translator)
    ON CONFLICT (user_id, content_slug) DO UPDATE
    SET access_type = 'creator'
    WHERE public.entitlements.access_type = 'admin';

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_asar_be_creator_ha ON public.work_creators;
CREATE TRIGGER trg_asar_be_creator_ha
    AFTER INSERT OR UPDATE ON public.work_creators
    FOR EACH ROW EXECUTE FUNCTION public.tg_asar_be_creator_ha();


-- -----------------------------------------------------------------------------
-- ز) اعطای دسترسی هنگام افزوده شدن اثر به جدول آثار پولی (premium_contents)
--
-- از آنجا که رکورد جدول premium_contents ممکن است پس از ثبت اولیه در جدول
-- work_creators ایجاد شود، این تریگر به محض پولی شدن اثر، دسترسی پدیدآورنده‌ی
-- آن را فعال می‌کند.
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.tg_premium_be_creator_ha()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
    INSERT INTO public.entitlements (user_id, content_slug, access_type)
    SELECT c.user_id, NEW.slug, 'creator'
    FROM public.creator_accounts c
    JOIN public.work_creators w ON w.slug = NEW.slug
    WHERE public.name_dar_rol(c.creator_name, w.author)
       OR public.name_dar_rol(c.creator_name, w.translator)
    ON CONFLICT (user_id, content_slug) DO UPDATE
    SET access_type = 'creator'
    WHERE public.entitlements.access_type = 'admin';
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_premium_be_creator_ha ON public.premium_contents;
CREATE TRIGGER trg_premium_be_creator_ha
    AFTER INSERT ON public.premium_contents
    FOR EACH ROW EXECUTE FUNCTION public.tg_premium_be_creator_ha();


-- -----------------------------------------------------------------------------
-- ح) تابع اجرای دستی برای همگام‌سازی کامل دسترسی پدیدآورندگان
--
-- نحوه‌ی اجرا: SELECT public.hamsan_kardan_creators();
-- خروجی این تابع تعداد رکوردهای جدید ایجادشده را برمی‌گرداند (عدد صفر نشان‌دهنده‌ی
-- کامل بودن دسترسی‌های فعلی است).
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.hamsan_kardan_creators()
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    tedad integer;
BEGIN
    INSERT INTO public.entitlements (user_id, content_slug, access_type)
    SELECT c.user_id, p.slug, 'creator'
    FROM public.creator_accounts c
    JOIN public.premium_contents p ON EXISTS (
        SELECT 1 FROM public.work_creators w
        WHERE w.slug = p.slug
          AND (public.name_dar_rol(c.creator_name, w.author)
               OR public.name_dar_rol(c.creator_name, w.translator))
    )
    ON CONFLICT (user_id, content_slug) DO UPDATE
    SET access_type = 'creator'
    WHERE public.entitlements.access_type = 'admin';

    GET DIAGNOSTICS tedad = ROW_COUNT;
    RETURN tedad;
END;
$$;


-- -----------------------------------------------------------------------------
-- ط) به‌روزرسانی سیاست امنیتی (RLS) جدول premium_contents
--
-- افزودن مقدار 'creator' به فهرست نوع دسترسی‌های مجاز برای خواندن محتوای پولی،
-- تا رفتار پایگاه‌داده در درخواست‌های مستقیم مرورگر و درخواست‌های ورکر یکسان باشد.
-- -----------------------------------------------------------------------------
DROP POLICY IF EXISTS "Users can read their purchased contents" ON public.premium_contents;
CREATE POLICY "Users can read their purchased contents"
    ON public.premium_contents
    FOR SELECT TO authenticated
    USING (
        EXISTS (
            SELECT 1 FROM public.entitlements
            WHERE user_id = auth.uid()
              AND content_slug = premium_contents.slug
              AND access_type IN ('purchase', 'gift', 'subscription', 'admin', 'promo', 'creator')
        )
    );


-- -----------------------------------------------------------------------------
-- ی) تکمیل ستون‌های جدول work_creators
--
-- اسکریپت build.py هنگام ارسال اطلاعات هر اثر، سه ستون تصویر جلد (cover)،
-- پولی بودن اثر (is_premium) و درصد سهم پدیدآورنده (creator_share) را نیز
-- ارسال می‌کند. تعریف این ستون‌ها با IF NOT EXISTS از بروز خطای PGRST204 هنگام
-- ساخت پروژه جلوگیری می‌کند.
-- -----------------------------------------------------------------------------
ALTER TABLE public.work_creators ADD COLUMN IF NOT EXISTS cover text;
ALTER TABLE public.work_creators ADD COLUMN IF NOT EXISTS is_premium boolean NOT NULL DEFAULT false;
ALTER TABLE public.work_creators ADD COLUMN IF NOT EXISTS creator_share integer;


-- =============================================================================
-- راهنمای دستورات مدیریتی (برای اجرای دستی در صورت نیاز)
-- =============================================================================


-- -----------------------------------------------------------------------------
-- ۱. افزودن یک پدیدآورنده به جدول
--
-- نشانی ایمیل حساب کاربری و نام دقیق پدیدآورنده (مطابق فرانت‌متر آثار) را جایگزین
-- کنید. پس از اجرای این دستور، تریگر «د» به‌طور خودکار دسترسی آثار او را فعال می‌کند.
-- -----------------------------------------------------------------------------
-- INSERT INTO public.creator_accounts (user_id, creator_name, note)
-- SELECT u.id, 'نیما م. اشرفی', 'مترجم'
-- FROM auth.users u
-- WHERE u.email ILIKE 'neshani@example.com'
-- ON CONFLICT (user_id) DO NOTHING;


-- -----------------------------------------------------------------------------
-- ۲. مشاهده‌ی فهرست پدیدآورندگان ثبت‌شده و تعداد آثار بازشده برای هر نفر
-- -----------------------------------------------------------------------------
-- SELECT u.email, c.creator_name, c.note, c.added_at,
--        (SELECT count(*) FROM public.entitlements e
--          WHERE e.user_id = c.user_id AND e.access_type = 'creator') AS tedad_asar
-- FROM public.creator_accounts c
-- JOIN auth.users u ON u.id = c.user_id
-- ORDER BY c.added_at;


-- -----------------------------------------------------------------------------
-- ۳. لغو دسترسی پدیدآورندگی یک کاربر
--
-- با حذف نام پدیدآورنده، تریگر «ه» رکوردهای دسترسی از نوع 'creator' را پاک می‌کند.
-- -----------------------------------------------------------------------------
-- DELETE FROM public.creator_accounts
-- WHERE creator_name = 'نیما م. اشرفی';


-- -----------------------------------------------------------------------------
-- ۴. بررسی نام‌های ثبت‌شده‌ای که با هیچ اثری تطبیق نیافته‌اند
--
-- اگر نامی در خروجی این پرس‌وجو دیده شود، یعنی رسم‌الخط یا نیم‌فاصله‌ی آن با نام
-- درج‌شده در فرانت‌متر آثار تفاوت دارد.
-- -----------------------------------------------------------------------------
-- SELECT c.creator_name
-- FROM public.creator_accounts c
-- WHERE NOT EXISTS (
--     SELECT 1 FROM public.work_creators w
--     WHERE public.name_dar_rol(c.creator_name, w.author)
--        OR public.name_dar_rol(c.creator_name, w.translator));


-- -----------------------------------------------------------------------------
-- ۵. همگام‌سازی دستی کل جدول
-- -----------------------------------------------------------------------------
-- SELECT public.hamsan_kardan_creators();