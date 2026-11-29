-- =============================================================================
-- ۳۳) مدیران کل سایت
--
-- تا امروز دو نقش وجود داشت: پدیدآورنده، که با تریگر پایگاه‌داده فقط اثر
-- خودش را باز می‌کرد، و کارمند دفتر (site_staff)، که ردیف‌های دسترسی برای
-- همه‌ی آثار پولی می‌گرفت. هیچ‌کدام «همه‌چیز، بدون ردیف دسترسی» نبود.
--
-- این فایل نقش سوم را می‌سازد: فهرستی از نشانی‌های ایمیل که هر کس با آن
-- وارد شود، تمام متن‌های پولی سایت را می‌خواند و می‌تواند بی‌پرداخت کارت
-- هدیه صادر کند. کلید، ایمیل است و نه شناسه‌ی کاربر، تا افزودن یا برداشتن
-- یک مدیر فقط یک ردیف در داشبورد Supabase باشد؛ نه کد، نه دیپلوی.
--
-- قاعده‌ی ایمیل یک‌جا و در یک تریگر نرمال می‌شود: lower(trim(email)). پس
-- دفتر می‌تواند نشانی را با هر حرف بزرگ و کوچکی وارد کند و همان ردیف
-- شناخته شود.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- الف) جدول فهرست
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.site_admins (
    email      TEXT PRIMARY KEY,
    note       TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    CONSTRAINT site_admins_email_not_blank_chk CHECK (btrim(email) <> '')
);

COMMENT ON TABLE public.site_admins IS
    'نشانی‌های ایمیل مدیران کل سایت. ورود با هر کدام، همه‌ی آثار پولی را باز می‌کند.';

-- -----------------------------------------------------------------------------
-- ب) نرمال‌سازی ایمیل
--
-- lower و trim پیش از نوشتن انجام می‌شود و نه هنگام خواندن، تا مقایسه‌ها
-- یک شکل داشته باشند و UNIQUE هم دو ردیف هم‌معنی نپذیرد: Admin@X.com و
-- admin@x.com یک نفرند.
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.normalize_site_admin_email()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    NEW.email := lower(btrim(NEW.email));
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS site_admins_normalize_email ON public.site_admins;
CREATE TRIGGER site_admins_normalize_email
    BEFORE INSERT OR UPDATE OF email ON public.site_admins
    FOR EACH ROW EXECUTE FUNCTION public.normalize_site_admin_email();

-- -----------------------------------------------------------------------------
-- ج) دسترسی جدول
--
-- فهرست مدیران هیچ‌گاه از مرورگر خوانده نمی‌شود. نه anon و نه authenticated
-- هیچ مجوزی ندارند، و هیچ سیاستی هم برایشان نوشته نمی‌شود؛ RLS روشن است و
-- service_role به‌خاطر bypassrls تنها راه خواندن و نوشتن است.
-- -----------------------------------------------------------------------------
ALTER TABLE public.site_admins ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON public.site_admins FROM anon, authenticated;
GRANT ALL ON public.site_admins TO service_role;

-- -----------------------------------------------------------------------------
-- د) تابع پرسش
--
-- سیاست RLS جدول premium_contents با کلید anon و JWT خود خواننده اجرا
-- می‌شود و به site_admins دسترسی ندارد. این تابع SECURITY DEFINER تنها
-- پلی است که همان پرسش را ممکن می‌کند و پاسخش هم فقط یک boolean است؛ نه
-- ایمیل کسی را برمی‌گرداند و نه ردیفی را نشان می‌دهد.
--
-- auth.uid() هم شرط است، تا نشست بی‌کاربر (anon) هرگز true نگیرد، حتی اگر
-- روزی claim‌های عجیبی روی توکنی نشست.
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.is_site_admin()
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
    SELECT auth.uid() IS NOT NULL
       AND EXISTS (
           SELECT 1
           FROM public.site_admins a
           WHERE a.email = lower(btrim(coalesce(auth.jwt() ->> 'email', '')))
       );
$$;

REVOKE ALL ON FUNCTION public.is_site_admin() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.is_site_admin() TO authenticated, service_role;

COMMENT ON FUNCTION public.is_site_admin() IS
    'آیا کاربر توکن جاری در فهرست مدیران کل است؟ تنها boolean برمی‌گرداند.';

-- -----------------------------------------------------------------------------
-- ه) قفل دوم متن پولی
--
-- /api/content/chunk دسترسی را با service key می‌سنجد و بعد خود متن را با
-- JWT خواننده از premium_contents می‌خواند. پس صرف عبور از ورکر کافی نیست:
-- این سیاست هم باید مدیر را بشناسد، وگرنه مدیر با ۴۰۳ پایگاه‌داده روبه‌رو
-- می‌شود در حالی که ورکر به او اجازه داده است.
--
-- نام سیاست همان نام پیشین می‌ماند تا این فایل جای ۳۲ را بگیرد و دو سیاست
-- هم‌زمان روی یک جدول نماند.
-- -----------------------------------------------------------------------------
DROP POLICY IF EXISTS "Users can read their purchased contents" ON public.premium_contents;
CREATE POLICY "Users can read their purchased contents"
    ON public.premium_contents
    FOR SELECT TO authenticated
    USING (
        public.is_site_admin()
        OR EXISTS (
            SELECT 1 FROM public.entitlements
            WHERE user_id = auth.uid()
              AND content_slug = premium_contents.slug
              AND access_type IN ('purchase', 'gift', 'subscription', 'admin', 'promo', 'creator')
        )
    );

-- -----------------------------------------------------------------------------
-- و) مدیران نخست
--
-- ردیف‌های مدیر در پایگاه‌داده‌ی تولیدی به‌صورت خصوصی و بیرون از این مخزن
-- کاشته شده‌اند. نشانی‌های ایمیل عمداً در این فایل نیستند: هر کس این فایل را
-- بخواند، فهرست آماده‌ی هدف‌های فیشینگ را دارد. برای افزودن یا برداشتن یک
-- مدیر، فقط یک ردیف در داشبورد Supabase بسازید یا پاک کنید؛ نه کد، نه دیپلوی.
-- -----------------------------------------------------------------------------
