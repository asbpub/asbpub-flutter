# asb-guard — «نگهبان اسب» (@asb_guard_bot)

The group's keeper. Its own Worker, apart from `asb-backend` ("forms"): one bot
token, one KV namespace, nothing else.

## What it does (only in a group where `ADMIN_ID` is an admin)

| Rule | Action | Notice (removes itself after ~1 minute) |
|---|---|---|
| Forward from a channel other than `ALLOWED_CHANNEL` | delete | «لطفاً از کانال‌های دیگر در این گروه مطلبی بازفرست نکنید. 💛» |
| A link that is not asbpub.ir (or t.me/`ALLOWED_CHANNEL`) | delete (also on edit) | «فقط لینک‌های نشر اسب را می‌توانید ارسال کنید. 💛» |
| Any message 01:00–06:00 Tehran time | delete | «اکنون زمان خاموشی گروه است. …» |
| `/report` as a reply | the message goes to `ADMIN_ID`; the command is deleted | «پیام شما برای مدیرها فرستاده شد. 💛» |

Admins, an admin posting as the group, and the linked channel's own posts are
never touched. Service messages are left alone. One notice of a kind at a time.

## Setup (once)

```
cd asb-guard
npx wrangler kv namespace create GUARD_KV     # paste the id into wrangler.toml
npx wrangler secret put BOT_TOKEN             # from BotFather
npx wrangler secret put WEBHOOK_SECRET        # any long random string
npx wrangler secret put ADMIN_ID              # the publisher's numeric Telegram id
npx wrangler deploy
```

Then open `https://asb-guard.<account>.workers.dev/setup?key=<WEBHOOK_SECRET>`
once: it registers the webhook and the `/report — گزارش` command. Make the bot an
admin of the group with "Delete messages". The publisher sends `/start` to the
bot once so it may write to them.

Tests: `tests/asb-guard.test.js`.
