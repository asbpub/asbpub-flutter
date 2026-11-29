# SMS hook staging Worker

This folder is a separate Cloudflare Worker. A bare `npx wrangler deploy` run
here reads the local `wrangler.toml`, whose name is `asb-sms-hook-staging`, and
cannot update the production `forms` Worker. There are no production bindings,
vars or secrets in this folder.

Do not run `npx wrangler deploy` from the repository root for this test. The
first command below proves which config is being used.

## Deploy staging (Windows cmd, run later)

```
cd C:\Users\amirm\Documents\GitHub\asbpub\tools\sms-hook-staging
type wrangler.toml
```

The first line must be:

```
name = "asb-sms-hook-staging"
```

If it is anything else, stop. Otherwise:

```
npx wrangler deploy
```

This creates the Worker and its own `SMS_HOOK_DO` namespace. Then set its
secrets, one command each; paste the value when prompted:

```
npx wrangler secret put SMS_HOOK_SECRET
npx wrangler secret put SMS_IR_API_KEY
npx wrangler secret put SMS_PHONE_HASH_SECRET
npx wrangler secret put SMS_IR_TEMPLATE_ID
npx wrangler secret put SMS_HOOK_ENABLED
npx wrangler secret put SMS_HOOK_STATS_SECRET
```

- `SMS_HOOK_SECRET`: the `v1,whsec_...` value Supabase shows when the scratch
  Send SMS hook is created. Copy it from the dashboard; do not invent one.
- `SMS_IR_API_KEY`: the sms.ir sandbox key.
- `SMS_PHONE_HASH_SECRET`: random 32 bytes. It is not the same as the hook
  secret.
- `SMS_IR_TEMPLATE_ID`: the approved Verify template id.
- `SMS_HOOK_ENABLED`: type `true`. Anything else leaves the route inert (404).
- `SMS_HOOK_STATS_SECRET`: a separate random value for the stats header.

List the names later with `npx wrangler secret list`; values are never shown.

## Connect the scratch Supabase hook

Authentication -> Hooks -> Send SMS:

- URL:
  `https://asb-sms-hook-staging.<account>.workers.dev/api/hooks/send-sms`
- Secret: the same `v1,whsec_...` copied into `SMS_HOOK_SECRET`.

Supabase test phone numbers are expected to bypass the SMS hook. Tests 11-14
therefore use the owner's real Iranian number only after explicit approval.

## Caps, without a code change

Defaults: 1/minute, 3/hour and 5/24h per phone; 10/hour and 30/24h total. Each
can be overridden with a secret. From the same folder:

```
npx wrangler secret put SMS_CAP_PHONE_MINUTE
npx wrangler secret put SMS_CAP_PHONE_HOUR
npx wrangler secret put SMS_CAP_PHONE_DAY
npx wrangler secret put SMS_CAP_TOTAL_HOUR
npx wrangler secret put SMS_CAP_TOTAL_DAY
```

Type a positive integer at the prompt. Delete an override to return to its
default:

```
npx wrangler secret delete SMS_CAP_PHONE_MINUTE
```

Cloudflare documents `wrangler secret put` as creating a new Worker version
and deploying it immediately. No code build or code deploy is involved; the
next request after the version is live reads the new value. A request already
in flight may finish with the old value.

An invalid value (zero, negative, decimal, text, or an unsafe integer) falls
back to the default. It never becomes "no cap". To stop all sending use
`SMS_HOOK_ENABLED=false`, which returns 404 without reserving or calling
sms.ir.

## sms.ir template parameter name

The Verify request sends one parameter named `CODE` by default. If the approved
template uses another variable name, set it without a code change:

```
npx wrangler secret put SMS_IR_TEMPLATE_PARAM
```

Type the exact name: letters, digits and underscore, up to 64 characters. An
empty or invalid value falls back to `CODE`. The next request after the new
version is live reads it.

## Staging-only switches

These are read only by this folder's `index.mjs`:

```
npx wrangler secret put SMS_HOOK_FORCE_503
npx wrangler secret put SMS_HOOK_FAKE_SMS
```

- `SMS_HOOK_FORCE_503=true`: test 11. Returns 503 before any reservation or
  send. Delete it after the retry check.
- `SMS_HOOK_FAKE_SMS=ok`: simulates a successful send; spends no SMS credit.
- `SMS_HOOK_FAKE_SMS=fail`: simulates a definite sms.ir rejection.
- `SMS_HOOK_FAKE_SMS=slow`: lets the real client time out without a network
  call.
- Delete `SMS_HOOK_FAKE_SMS` before the one real send in test 14.

## Stats

Read-only counts, guarded by its own header. A missing or wrong header is 404.

```
curl -s -H "X-Asb-Sms-Stats-Secret: <stats-secret>" https://asb-sms-hook-staging.<account>.workers.dev/api/hooks/send-sms/stats
```

The response contains only counts for the last hour and last 24 hours: `sent`,
`blocked_total`, and `blocked_by_reason` split into `cap_phone`, `cap_total`,
`unsupported_number` and `sms_ir_failure`. There are no phone numbers, hashes
or event rows. `sent` also includes ambiguous results that may have left the
Worker but were kept as spent.

Sent counts come from spent rows and are exact. Blocked counts come from hourly
buckets, one key per (hour bucket, reason), so the blocked figures are
hour-aligned: a bucket that started before the window is not included, and at
most 24 buckets per reason are kept. A blocked request writes no per-request
row and no id index; a refund deletes the spent row and its index, then bumps
the `sms_ir_failure` bucket. This keeps storage bounded even during a flood of
rejected requests.

Idempotency remembers only ids of spent rows. A retry of a blocked or refunded
request has no stored id, so it is evaluated again and is never answered 200
without a send. The five-minute webhook timestamp window remains the replay
limit.

## Tests 10-14

- **10:** signature unit tests plus signed and unsigned curl requests to the
  staging hook. Expect 200 and 401.
- **11:** set `SMS_HOOK_FORCE_503=true`; request a real code; confirm Supabase
  retries, the same `webhook-id` arrives, and no SMS was sent. Delete the
  switch. The no-double-send part is covered by the idempotency unit test.
- **12:** force a low cap, request through Supabase until the hook returns 400.
  Then run the SQL below. Expected: zero rows.
- **13:** use low caps and `SMS_HOOK_FAKE_SMS=ok`, then drive signed requests
  to check every window and the exact total. For any 400 that Supabase itself
  produced, run the SQL below. Expected: zero rows.
- **14:** `SMS_HOOK_FAKE_SMS=slow` checks the four-second abort; then delete it
  and make exactly one real send to the owner's number after explicit approval.

### Half-created user check (tests 12 and 13)

After a hook-level 400 that came through Supabase, run this in the scratch SQL
editor. Supabase stores the phone without the plus (for example
`989121234567`), so compare the digits:

```sql
select u.id, u.phone, u.phone_confirmed_at, u.created_at,
       (p.id is not null) as profile_exists
from auth.users u
left join public.profiles p on p.id = u.id
where replace(u.phone, '+', '') = '989121234567';
```

Zero rows means no half-created account remains. If any row remains, report it
clearly with its `phone_confirmed_at` and `profile_exists`; do not silently
delete it.

A non-Iran or malformed phone is refused with 400 `phone_not_supported`; the
same events appear in stats under the reason `unsupported_number`.

## Production is separate

This branch does not add the route to `src/index.js` and does not change
`asb-backend/wrangler.toml`. Production does not run on the `forms` Worker at all:
it is its own Worker, in `asb-sms-hook/` at the repository root, with its own
`wrangler.toml`, its own `SMS_HOOK_DO` binding and its own first migration tag
(`v1`). Read `asb-sms-hook/README.md` for the deploy order, the secret list and
the kill switch. Nothing in this staging folder is part of that procedure, and no
migration is added to `forms` for this hook.
