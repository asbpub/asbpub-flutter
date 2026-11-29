-- 22: کیف پول پدیدآورندگان
-- سهم پدیدآورنده از هر اثر جداگانه تعیین می‌شود: کلید فرانت‌مترِ «creator_share»
-- در فایل md هر اثر (درصد سهم از مبلغ فروش)، که بیلد آن را در ستون
-- work_creators.creator_share بالا می‌فرستد. اگر اثری این کلید را نداشته باشد
-- ورکر سهمی برایش محاسبه نمی‌کند و پیام فروش هم برای پدیدآورنده نمی‌رود.

ALTER TABLE public.work_creators ADD COLUMN IF NOT EXISTS creator_share INTEGER;

-- شناسنامه‌ی پدیدآورنده در ربات کیف پول
CREATE TABLE IF NOT EXISTS public.creators (
    id              BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    full_name       TEXT NOT NULL UNIQUE,      -- دقیقاً همان نام وبگاه
    telegram_user_id TEXT,
    card_number     TEXT,
    registered_at   TIMESTAMPTZ DEFAULT now() NOT NULL
);

-- دفتر سهم‌ها: یک ردیف به‌ازای هر فروش تأییدشده
CREATE TABLE IF NOT EXISTS public.royalty_ledger (
    id               BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    order_id         UUID UNIQUE REFERENCES public.orders(id),
    order_code       TEXT,
    slug             TEXT,
    title            TEXT,
    payee_name       TEXT NOT NULL,            -- نویسنده یا مترجمِ اثر
    payee_role       TEXT,
    share_percent    INTEGER NOT NULL,
    order_amount     INTEGER NOT NULL,
    creator_amount   INTEGER NOT NULL,
    publisher_amount INTEGER NOT NULL,
    created_at       TIMESTAMPTZ DEFAULT now() NOT NULL
);

CREATE INDEX IF NOT EXISTS royalty_ledger_payee_idx ON public.royalty_ledger (payee_name);

-- درخواست‌های برداشت وجه
CREATE TABLE IF NOT EXISTS public.withdrawals (
    id               BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    full_name        TEXT NOT NULL,
    telegram_user_id TEXT,
    amount           INTEGER NOT NULL,
    card_number      TEXT,
    status           TEXT NOT NULL DEFAULT 'requested',  -- requested | settled
    requested_at     TIMESTAMPTZ DEFAULT now() NOT NULL,
    settled_at       TIMESTAMPTZ
);

CREATE INDEX IF NOT EXISTS withdrawals_payee_idx ON public.withdrawals (full_name);

ALTER TABLE public.creators ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.royalty_ledger ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.withdrawals ENABLE ROW LEVEL SECURITY;