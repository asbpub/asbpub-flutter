-- =============================================================================
-- ۱۳ — دسترسی پدیدآورنده به ربات تلگرام
--
-- هدف: پدیدآورنده بتواند به کامنت‌های اثر خودش پاسخ بدهد، در یک گفت‌وگوی
-- خصوصی با ربات، و هیچ کار دیگری نتواند بکند. نه گروه خصوصی شما را ببیند،
-- نه کامنت پاک کند، نه کسی را مسدود کند، نه کامنت آثار دیگران را ببیند.
--
-- این فایل را یک بار در SQL Editor سوپابیس اجرا کن.
-- =============================================================================


-- -----------------------------------------------------------------------------
-- ۱) نقشه‌ی «هر اثر مالِ کیست»
--
-- این جدول را دستی پر نمی‌کنی. build.py هر بار که اجرا شود خودش پرش می‌کند،
-- از روی همان author و translator و editor که در فرانت‌متر نوشته‌ای.
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.work_creators (
    url        TEXT PRIMARY KEY,          -- /main/magazine/name-of-work
    slug       TEXT NOT NULL,
    title      TEXT NOT NULL,
    author     TEXT,
    translator TEXT,
    editor     TEXT,
    updated_at TIMESTAMPTZ DEFAULT now() NOT NULL
);

ALTER TABLE public.work_creators ENABLE ROW LEVEL SECURITY;
-- هیچ سیاستی ندارد، یعنی از مرورگر اصلاً خوانده نمی‌شود.
-- فقط وُرکر با کلید سرویس به آن دسترسی دارد.


-- -----------------------------------------------------------------------------
-- ۲) چه کسی اجازه‌ی حرف زدن دارد، و به چه نامی
--
-- این یکی را خودت پر می‌کنی — یک ردیف برای هر پدیدآورنده.
--
--   creator_name  باید مو به مو همان چیزی باشد که در فرانت‌متر نوشته‌ای.
--                 یک نیم‌فاصله فرق کند، اثر به او وصل نمی‌شود.
--   role          نقشش: author یا translator یا editor
--   invite_code   کدی که به او می‌دهی تا خودش را به ربات معرفی کند
--   telegram_user_id  خالی می‌ماند؛ وقتی کد را زد، ربات خودش پرش می‌کند
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.creator_bot_access (
    id               UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    creator_name     TEXT NOT NULL,
    role             TEXT NOT NULL CHECK (role IN ('author', 'translator', 'editor')),
    invite_code      TEXT UNIQUE,
    telegram_user_id BIGINT UNIQUE,
    telegram_name    TEXT,
    enabled          BOOLEAN NOT NULL DEFAULT true,
    created_at       TIMESTAMPTZ DEFAULT now() NOT NULL,
    bound_at         TIMESTAMPTZ
);

ALTER TABLE public.creator_bot_access ENABLE ROW LEVEL SECURITY;
-- باز هم بدون سیاست: فقط وُرکر.


-- =============================================================================
-- کارهای روزمره — این پایین دفترچه‌ی دستور است، نه بخشی از ساخت جدول.
-- هر بار که لازم شد، همان تکه را جدا اجرا کن.
-- =============================================================================


-- -----------------------------------------------------------------------------
-- الف) دعوت کردن یک پدیدآورنده
--
-- نام و نقش را عوض کن و اجرا کن. نتیجه یک کد به تو می‌دهد؛ همان را برای او
-- بفرست و بگو در گفت‌وگوی خصوصی با ربات این را بنویسد:
--
--     /start کد
--
-- کد یک‌بارمصرف است: به‌محض این‌که یک نفر آن را زد، سوخته می‌شود.
-- -----------------------------------------------------------------------------
INSERT INTO public.creator_bot_access (creator_name, role, invite_code)
VALUES ('نیما م. اشرفی', 'translator', encode(gen_random_bytes(6), 'hex'))
RETURNING creator_name, role, invite_code;


-- -----------------------------------------------------------------------------
-- ب) دیدن این‌که چه کسی وصل شده و چه کسی هنوز نه
-- -----------------------------------------------------------------------------
SELECT creator_name,
       role,
       CASE WHEN telegram_user_id IS NULL THEN '⏳ هنوز وصل نشده' ELSE '✅ وصل است' END AS vaziat,
       telegram_name,
       invite_code,
       enabled,
       bound_at
FROM public.creator_bot_access
ORDER BY created_at DESC;


-- -----------------------------------------------------------------------------
-- ج) بستن دسترسی یک نفر
--
-- پاکش نکن، خاموشش کن. این‌طوری اگر بعداً پشیمان شدی فقط دوباره true می‌کنی،
-- و سابقه هم می‌ماند.
-- -----------------------------------------------------------------------------
UPDATE public.creator_bot_access
SET enabled = false
WHERE creator_name = 'نام پدیدآورنده';


-- -----------------------------------------------------------------------------
-- د) کد تازه برای کسی که کدش را گم کرده
--
-- پیوندِ قبلی را باز می‌کند و کد نو می‌دهد.
-- -----------------------------------------------------------------------------
UPDATE public.creator_bot_access
SET invite_code      = encode(gen_random_bytes(6), 'hex'),
    telegram_user_id = NULL,
    telegram_name    = NULL,
    bound_at         = NULL
WHERE creator_name = 'نام پدیدآورنده'
RETURNING creator_name, invite_code;


-- -----------------------------------------------------------------------------
-- ه) بررسی: این پدیدآورنده به چه آثاری دسترسی دارد؟
--
-- اگر نتیجه خالی بود، تقریباً همیشه یعنی نام در creator_bot_access با نامی که
-- در فرانت‌متر نوشته‌ای مو به مو یکی نیست. اول این را چک کن.
-- -----------------------------------------------------------------------------
SELECT a.creator_name, a.role, w.title, w.url
FROM public.creator_bot_access a
JOIN public.work_creators w
  ON  (a.role = 'author'     AND w.author     = a.creator_name)
   OR (a.role = 'translator' AND w.translator = a.creator_name)
   OR (a.role = 'editor'     AND w.editor     = a.creator_name)
WHERE a.creator_name = 'نام پدیدآورنده'
ORDER BY w.title;


-- -----------------------------------------------------------------------------
-- و) دیدن نقشه‌ی آثار (همان که build.py پر کرده)
-- -----------------------------------------------------------------------------
SELECT url, title, author, translator, editor
FROM public.work_creators
ORDER BY updated_at DESC;
