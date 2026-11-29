# asb-sms-hook — the production SMS login hook

A separate Cloudflare Worker for the Supabase Auth **Send SMS** hook. It exists
so the hook does not have to live inside the site's `forms` Worker: adding a
Durable Object class to a deployed Worker blocks dashboard version rollback for
that Worker, and `forms` holds credentials this hook has no business seeing.

This folder is the whole Worker. `wrangler.toml` names it `asb-sms-hook`, binds
one Durable Object (`SMS_HOOK_DO` / `SmsHookDO`) and carries one migration tag
(`v1`) belonging to this Worker alone. There is no key/value namespace, no cron
trigger and no plain-text variable.

The code is shared, the deployment is not. `index.mjs` imports
`routeSmsHook` and re-exports `SmsHookDO` from `../asb-backend/src/sms-hook.js`
and imports nothing else — not the `forms` entry, not the database, not the
Telegram bot. `tools/sms-hook-staging` is a different Worker with different
counters; its local-only switches are read there and never here.

## What it answers

| Method | Path | Behaviour |
| --- | --- | --- |
| `POST` | `/api/hooks/send-sms` | the hook: verifies the signature, reserves a slot, sends through sms.ir |
| `GET` | `/api/hooks/send-sms/stats` | counters, guarded by the `x-asb-sms-stats-secret` request header |

Everything else — a trailing slash, an extra segment, a wrong method, `/` — is
an empty `404` with no body, no `Access-Control-*` header and no explanation.
The same empty `404` is returned while `SMS_HOOK_ENABLED` is not exactly
`true`, so an unconfigured Worker is indistinguishable from a non-existent one.

## Deploy

Three steps, in this order:

1. **Deploy first, with no secrets set.** The Worker starts and answers an empty
   `404` on every path, including the two hook paths, because `SMS_HOOK_ENABLED`
   does not exist yet and the flag must be exactly `true`.
2. **Then set the secrets** listed in the next section.
3. **Then paste the URL and the signing value into Supabase.**

Deploying first is the reviewed direction because the deploy is what creates this
Worker and, through the `v1` migration it carries, provisions the `SmsHookDO`
namespace. Before any secret exists, `SMS_HOOK_ENABLED` is unset and both hook
paths answer an empty `404`, so that dormant state is exactly what we confirm on
the live host first. We make no claim about what `wrangler secret put` does to a
Worker name that has never been deployed — that behaviour is not verified here.

```
cd C:\Users\amirm\Documents\GitHub\asbpub\asb-sms-hook
type wrangler.toml
```

The first line must be `name = "asb-sms-hook"`. If it is anything else, stop.
Then, from this folder only, and always through the `.cmd` shim (PowerShell here
blocks `npx.ps1`):

```
npx.cmd wrangler deploy --dry-run --outdir %TEMP%\asb-sms-hook-check
npx.cmd wrangler deploy
```

Keep that output directory outside the repository. Writing build output into
`asb-sms-hook` adds a fourth entry to the folder and dirties `git status`.
`%TEMP%` only expands in cmd.exe; in Git Bash or PowerShell it stays literal and
creates a folder named `%TEMP%` right here, so there use the full path
`C:\Users\amirm\AppData\Local\Temp\asb-sms-hook-check`.

Never run `npx.cmd wrangler deploy` from the repository root for this Worker.

## Secrets

Set these one at a time with `wrangler secret put`, from this folder. **Do not
write any real secret value anywhere** — not in `wrangler.toml`, not in a
commit, not in an issue, not in this file.

```
npx.cmd wrangler secret put SMS_HOOK_ENABLED
npx.cmd wrangler secret put SMS_HOOK_SECRET
npx.cmd wrangler secret put SMS_HOOK_STATS_SECRET
npx.cmd wrangler secret put SMS_IR_API_KEY
npx.cmd wrangler secret put SMS_IR_TEMPLATE_ID
npx.cmd wrangler secret put SMS_PHONE_HASH_SECRET
```

- `SMS_HOOK_ENABLED` — the only switch. `true` mounts the routes; anything
  else, including an empty value, answers `404`.
- `SMS_HOOK_SECRET` — the signing value Supabase shows when the hook is
  created (a `v1,` prefix and a base64 key). Copy it from the dashboard.
- `SMS_HOOK_STATS_SECRET` — a separate random value, presented as a header.
  Never reuse the hook secret for it.
- `SMS_IR_API_KEY` — the sms.ir API key for the production account.
- `SMS_IR_TEMPLATE_ID` — the approved Verify template id (digits only).
- `SMS_PHONE_HASH_SECRET` — a random 32-byte value used to hash a phone number
  into the per-number counter. It is not sent to sms.ir and is never logged.

Optional, also secrets, only when a default must change:

- `SMS_IR_TEMPLATE_PARAM` — the template placeholder that receives the OTP.
  Defaults to `CODE`.
- `SMS_CAP_PHONE_MINUTE`, `SMS_CAP_PHONE_HOUR`, `SMS_CAP_PHONE_DAY`,
  `SMS_CAP_TOTAL_HOUR`, `SMS_CAP_TOTAL_DAY` — the send ceilings. Defaults are
  1 per number per minute, 3 per hour, 5 per day, and 10 / 30 per Worker hour
  and day.

`npx.cmd wrangler secret list` shows the names; the values are never printed.

## The hook URL Supabase must call

```
https://asb-sms-hook.asbpub.workers.dev/api/hooks/send-sms
```

This is the workers.dev address the Worker gets once it is deployed; confirm
the exact hostname in the deploy output before pasting it into Supabase. In
Authentication → Hooks → Send SMS, use that URL and the same signing value as
`SMS_HOOK_SECRET`. The hook expects `200` with `{}` as the success body; a
`4xx` from this Worker is Supabase telling the user the code was not sent.

## Kill switch

Two ways, either is enough:

1. `npx.cmd wrangler secret put SMS_HOOK_ENABLED` and set it to `false`
   (`SMS_HOOK_ENABLED=false`). The Worker keeps running and answers an empty
   `404` on both paths; no SMS is sent and no slot is spent. This is the fast
   one and needs no redeploy.
2. Turn the hook off in the Supabase dashboard (Authentication → Hooks). Supabase
   stops calling this Worker.

Either way, **SMS / phone-number login stops working for users.** This Worker is
the only thing that delivers the code, so with it off no code is ever sent, and
a `404` back from it is a sign-in failure the user sees. Email login is
unaffected — it never reaches this Worker.

If the switch is turned back on, the Worker sends again within its caps.

## Never delete the Durable Object class

**Never delete the `SmsHookDO` class**, and never rewrite the `v1` migration once
deployed. The class holds the only record of which numbers were texted and when,
so the limits per number and per day live nowhere else.

What the platform documents
([Durable Object class migrations](https://developers.cloudflare.com/durable-objects/reference/durable-object-class-migrations-legacy/)):

- "Running a Delete migration will delete all Durable Objects associated with the
  deleted class, including all of their stored data."
- "After a Rename or Transfer migration, requests to the destination Durable
  Object class will have access to the source Durable Object's stored data."
- "All migrations are applied at deployment."
- "Each migration can only be applied once per environment."
- "Rollbacks cannot cross a lifecycle change"
  ([Durable Object class exports](https://developers.cloudflare.com/durable-objects/reference/durable-objects-migrations/)).

That is the entire list — each bullet quoted from those pages, nothing added.

**Our understanding (not stated in the docs).** Reading the above, we expect that
deleting the Worker takes its Durable Object namespaces with it, and that renaming
the class without a matching Rename migration starts the new class empty, so every
per-number counter would read as zero. The worry behind that is a rate-limit bypass:
the ledger, not the code, is what stops one number being texted again. Neither
sentence is written on those pages and we have not verified either reading, so treat
both as assumptions, not as documentation.

So keep the class name, the binding name and the `v1` tag exactly as they are.
Retiring the Worker for real is a separate, reviewed change: it needs a new
migration tag with `deleted_classes = ["SmsHookDO"]`, run only after the ledger
is no longer needed.

## Checks

`tests/sms-hook-worker.test.js` (offline, `node --test`) covers the config, the
route allow-list, the flag, the silent `404`, that the staging switches cannot
steer this entry, and the order and safety of the commands written above.
