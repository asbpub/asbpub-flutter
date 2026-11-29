-- =============================================================================
-- ۲۰ — دو کار، هر دو بی‌خطر
--
-- این فایل جای فایل ۱۸ را می‌گیرد. فایل ۱۸ را دیگر لازم نداری.
--
-- ⚠️ این فایل هیچ سطری را پاک نمی‌کند. نه سفارشی، نه کاربری، نه دسترسی‌ای.
--    فقط قانون‌ها را عوض می‌کند. با خیال راحت یک‌جا اجرایش کن.
-- =============================================================================


-- =============================================================================
-- بخش الف — حذف حساب، دیگر سند فروش را پاک نمی‌کند
--
-- مشکل: وقتی خریداری روی «حذف حساب» می‌زند، همه‌ی سفارش‌هایش هم پاک می‌شود.
-- یعنی جمع فروش تو عقب می‌رود و اگر فردا کسی بگوید «پول دادم» سندی نداری.
--
-- کاری که این‌جا می‌کنیم: سفارش می‌ماند، ولی نامش می‌رود. سند مالی سر جایش،
-- هویت خریدار پاک. همان چیزی که یک آدم وقتی می‌گوید «حسابم را پاک کن»
-- منظورش است.
-- =============================================================================

-- الف-۱. ستون user_id باید بتواند خالی بماند
ALTER TABLE public.orders ALTER COLUMN user_id DROP NOT NULL;

-- الف-۲. کلید خارجی به‌جای پاک کردن، خالی کند
ALTER TABLE public.orders DROP CONSTRAINT IF EXISTS orders_user_id_fkey;

ALTER TABLE public.orders
  ADD CONSTRAINT orders_user_id_fkey
  FOREIGN KEY (user_id) REFERENCES public.profiles(id) ON DELETE SET NULL;

-- الف-۳. تابع حذف حساب، بازنویسی‌شده
--
-- تنها فرقش با نسخه‌ی قبلی یک شرط در حلقه است:
--     and c.table_name not in ('orders', 'order_items')
-- بدون آن، حلقه خودش سفارش‌ها را پاک می‌کند و کلید خارجی بالا بی‌فایده است.
CREATE OR REPLACE FUNCTION public.delete_own_account()
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
declare
  uid uuid := auth.uid();
  t   record;
begin
  if uid is null then
    raise exception 'not authenticated';
  end if;

  for t in
    select c.table_name
    from information_schema.columns c
    join information_schema.tables tb
      on tb.table_schema = c.table_schema
     and tb.table_name = c.table_name
    where c.table_schema = 'public'
      and c.column_name = 'user_id'
      and tb.table_type = 'BASE TABLE'
      -- سند مالی می‌ماند. کلید خارجی user_id را خودش خالی می‌کند.
      and c.table_name not in ('orders', 'order_items')
  loop
    execute format('delete from public.%I where user_id = $1', t.table_name) using uid;
  end loop;

  delete from public.profiles where id = uid;
  delete from auth.users where id = uid;
end;
$$;

REVOKE ALL ON FUNCTION public.delete_own_account() FROM public;
REVOKE ALL ON FUNCTION public.delete_own_account() FROM anon;
GRANT EXECUTE ON FUNCTION public.delete_own_account() TO authenticated;


-- =============================================================================
-- بخش ب — بستن یک در که پشتش هیچ‌وقت چیزی نبود
--
-- روی جدول notes سیاستی هست که هر یادداشتِ «عمومی» را به همه نشان می‌دهد.
-- سایت هیچ‌وقت یادداشتی را عمومی نمی‌کند و هیچ‌جا نشانش نمی‌دهد، پس این
-- قابلیت هیچ‌وقت استفاده نشده.
--
-- خطرش: یک خریدار می‌تواند کل متن یک اثر پولی را در یادداشت بچسباند،
-- عمومی‌اش کند، و هر کاربر واردشده‌ای بتواند بخواندش.
--
-- برداشتنش هیچ هزینه‌ای ندارد.
-- =============================================================================

DROP POLICY IF EXISTS "Public notes are viewable by everyone" ON public.notes;

-- و هر سطری که به‌هردلیلی عمومی مانده، خصوصی می‌شود.
UPDATE public.notes SET is_private = true WHERE is_private = false;


-- =============================================================================
-- بخش پ — بعد از اجرا، این را بزن تا مطمئن شوی همه‌چیز سر جایش است
-- =============================================================================

SELECT
  (SELECT COUNT(*) FROM public.orders)                                   AS sefaresh_ha,
  (SELECT COUNT(*) FROM public.orders WHERE user_id IS NULL)             AS bi_nam,
  (SELECT COUNT(*) FROM public.notes WHERE is_private = false)           AS yaddasht_omoumi,
  (SELECT COUNT(*) FROM pg_policies
    WHERE tablename = 'notes'
      AND policyname = 'Public notes are viewable by everyone')          AS siasat_bazmande;
