-- =============================================================================
-- ۱۲ — جا افتادنِ 'promo' در سیاست دیوار پرداخت
--
-- مشکل: در فایل ۰۴، سیاستِ خواندنِ premium_contents فقط این چهار نوع را قبول
-- می‌کرد: purchase, gift, subscription, admin
-- یعنی اگر برای کسی سطری با نوع 'promo' می‌ساختی، سطر ساخته می‌شد ولی قفل
-- باز نمی‌شد. یک اشکالِ خاموش: هیچ خطایی نمی‌دادی و ساعت‌ها دنبال علتش
-- می‌گشتی.
--
-- این فایل همان سیاست را دوباره می‌سازد و 'promo' را اضافه می‌کند.
-- بی‌خطر است و هر چند بار که بخواهی می‌شود اجرایش کرد.
-- =============================================================================

DROP POLICY IF EXISTS "Users can read their purchased contents" ON public.premium_contents;

CREATE POLICY "Users can read their purchased contents"
    ON public.premium_contents
    FOR SELECT
    USING (
        EXISTS (
            SELECT 1 FROM public.entitlements
            WHERE user_id = auth.uid()
              AND content_slug = premium_contents.slug
              -- 'saved' عمداً این‌جا نیست: نشانک کردن یک اثر نباید قفلش را باز کند.
              AND access_type IN ('purchase', 'gift', 'subscription', 'admin', 'promo')
        )
    );


-- -----------------------------------------------------------------------------
-- بررسی: بعد از اجرا این را بزن و ببین 'promo' در متنِ سیاست هست یا نه.
-- -----------------------------------------------------------------------------
SELECT policyname, qual
FROM pg_policies
WHERE tablename = 'premium_contents';
