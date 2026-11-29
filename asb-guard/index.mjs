// asb-guard -- «نگهبان اسب» (@asb_guard_bot), the group's keeper.
//
// One small Worker, apart from the site's "forms" Worker on purpose: it holds
// only its own bot token and its own KV namespace, so nothing it does can
// touch the site, the database or the office bots. See README.md.
//
// What it does in a group where the publisher (ADMIN_ID) is an admin:
//   1. deletes a message forwarded from any channel but the publisher's own;
//   2. deletes a message carrying a link that is not نشر اسب's;
//   3. deletes every message sent in the quiet hours (01:00-06:00, Tehran);
//   4. /report as a reply sends that message to the publisher;
// Admins are never touched. Each notice the bot leaves in the group removes
// itself about a minute later, so the group does not fill up with them.

// ---------------------------------------------------------------------------
// The words. Each one approved by the publisher, letter for letter.
// ---------------------------------------------------------------------------
export const TEXT = {
    forward: 'لطفاً از کانال‌های دیگر در این گروه مطلبی بازفرست نکنید. 💛',
    link: 'فقط لینک‌های نشر اسب را می‌توانید ارسال کنید. 💛',
    quiet: 'اکنون زمان خاموشی گروه است. لطفاً پیام‌های خود را از ساعت ۶ صبح تا ۱ بامداد بفرستید. 💛',
    reported: 'پیام شما برای مدیرها فرستاده شد. 💛',
    reportCommand: 'گزارش',
};

const TG = 'https://api.telegram.org/bot';
const NOTICE_LIFETIME_MS = 60 * 1000;
const ADMIN_CACHE_SECONDS = 600;
// Iran has kept standard time all year since 2022: UTC+03:30, no clock change.
const TEHRAN_OFFSET_MIN = 210;
const QUIET_FROM_MIN = 60;      // 01:00
const QUIET_UNTIL_MIN = 360;    // 06:00

// ---------------------------------------------------------------------------
// Pure rules (exported for tests)
// ---------------------------------------------------------------------------

/** Minutes since midnight on the Tehran clock. */
export function tehranMinutes(date) {
    const utc = date.getUTCHours() * 60 + date.getUTCMinutes();
    return (utc + TEHRAN_OFFSET_MIN) % 1440;
}

/** True from 01:00 up to (not including) 06:00, Tehran time. */
export function isQuietTime(date) {
    const m = tehranMinutes(date);
    return m >= QUIET_FROM_MIN && m < QUIET_UNTIL_MIN;
}

const cleanChannel = (name) => String(name || '').trim().replace(/^@/, '').toLowerCase();

/**
 * 'block' when the message was forwarded from a channel other than ours,
 * otherwise 'allow'. A post the linked channel pushes into its discussion
 * group (is_automatic_forward) is the channel itself, never a forward.
 */
export function forwardVerdict(msg, allowedChannel) {
    if (!msg || msg.is_automatic_forward) return 'allow';
    const ours = cleanChannel(allowedChannel);
    const origin = msg.forward_origin;
    let channel = null;
    if (origin && origin.type === 'channel') channel = origin.chat || {};
    else if (!origin && msg.forward_from_chat && msg.forward_from_chat.type === 'channel') {
        channel = msg.forward_from_chat;
    }
    if (!channel) return 'allow';
    if (ours && cleanChannel(channel.username) === ours) return 'allow';
    return 'block';
}

/** Is this URL one of ours: the site, or the publisher's own channel? */
export function isOurLink(raw, allowedChannel) {
    let url;
    try {
        url = new URL(/^[a-z][a-z0-9+.-]*:/i.test(raw) ? raw : 'https://' + raw);
    } catch {
        return false;
    }
    const host = url.hostname.toLowerCase().replace(/\.$/, '');
    if (host === 'asbpub.ir' || host.endsWith('.asbpub.ir')) return true;
    const ours = cleanChannel(allowedChannel);
    if (ours && ['t.me', 'telegram.me', 'www.t.me'].includes(host)) {
        const first = url.pathname.split('/').filter(Boolean)[0] || '';
        return cleanChannel(first) === ours;
    }
    return false;
}

/** Every link Telegram found in the text or caption. */
export function linksIn(msg) {
    const out = [];
    for (const [text, entities] of [[msg.text, msg.entities], [msg.caption, msg.caption_entities]]) {
        if (!entities) continue;
        for (const e of entities) {
            // Offsets are UTF-16 units, the same units a JS string is indexed in.
            if (e.type === 'url' && text) out.push(text.slice(e.offset, e.offset + e.length));
            else if (e.type === 'text_link' && e.url) out.push(e.url);
        }
    }
    return out;
}

export function linkVerdict(msg, allowedChannel) {
    return linksIn(msg).every((u) => isOurLink(u, allowedChannel)) ? 'allow' : 'block';
}

export function isReportCommand(text) {
    return /^\/report(@asb_guard_bot)?(\s|$)/i.test(String(text || ''));
}

/** A link a group member can open to the message. */
export function messageLink(chat, messageId) {
    if (chat.username) return `https://t.me/${chat.username}/${messageId}`;
    return `https://t.me/c/${String(chat.id).replace(/^-100/, '')}/${messageId}`;
}

const escapeHtml = (s) => String(s).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');

/** «نام، » as a mention of the person, ahead of a notice. */
export function mentionPrefix(user) {
    const name = String(user.first_name || user.username || '').trim();
    if (!name) return '';
    return `<a href="tg://user?id=${Number(user.id)}">${escapeHtml(name)}</a>، `;
}

// ---------------------------------------------------------------------------
// Telegram and storage
// ---------------------------------------------------------------------------

async function tg(env, method, body) {
    try {
        const res = await fetch(TG + env.BOT_TOKEN + '/' + method, {
            method: 'POST',
            headers: { 'content-type': 'application/json' },
            body: JSON.stringify(body),
        });
        return await res.json();
    } catch (err) {
        console.log('telegram ' + method + ' failed: ' + err);
        return { ok: false };
    }
}

async function readJson(env, key, fallback) {
    const v = await env.GUARD_KV.get(key, 'json');
    return v == null ? fallback : v;
}

async function adminIds(env, chatId) {
    const key = 'admins:' + chatId;
    const cached = await env.GUARD_KV.get(key, 'json');
    if (cached) return cached;
    const r = await tg(env, 'getChatAdministrators', { chat_id: chatId });
    if (!r.ok) return null;
    const ids = r.result.map((m) => m.user.id);
    await env.GUARD_KV.put(key, JSON.stringify(ids), { expirationTtl: ADMIN_CACHE_SECONDS });
    return ids;
}

async function rememberGroup(env, chatId) {
    const groups = await readJson(env, 'groups', []);
    if (!groups.includes(chatId)) {
        groups.push(chatId);
        await env.GUARD_KV.put('groups', JSON.stringify(groups));
    }
}

/** Leave a notice in the group that removes itself about a minute later. */
async function notice(env, chatId, kind, text, user) {
    // The message it answers is gone, so the notice names its sender -- a
    // mention, which also tells them it is about them. One notice of a kind
    // per person at a time: five messages at 3 a.m. get one reply.
    const who = user && user.id ? user.id : 0;
    const pending = await readJson(env, 'pending', []);
    const now = Date.now();
    if (pending.some((p) => p.chat === chatId && p.kind === kind && (p.user || 0) === who
        && now - p.at < NOTICE_LIFETIME_MS)) return;
    const body = { chat_id: chatId, text, disable_notification: true };
    if (who) {
        body.text = mentionPrefix(user) + escapeHtml(text);
        body.parse_mode = 'HTML';
    }
    const r = await tg(env, 'sendMessage', body);
    if (!r.ok) return;
    pending.push({ chat: chatId, msg: r.result.message_id, kind, user: who, at: now });
    await env.GUARD_KV.put('pending', JSON.stringify(pending));
}

async function removeDueNotices(env) {
    const pending = await readJson(env, 'pending', []);
    if (!pending.length) return;
    const now = Date.now();
    const due = pending.filter((p) => now - p.at >= NOTICE_LIFETIME_MS);
    if (!due.length) return;
    for (const p of due) await tg(env, 'deleteMessage', { chat_id: p.chat, message_id: p.msg });
    const left = pending.filter((p) => now - p.at < NOTICE_LIFETIME_MS);
    await env.GUARD_KV.put('pending', JSON.stringify(left));
}

// ---------------------------------------------------------------------------
// Updates
// ---------------------------------------------------------------------------

async function handleMessage(env, msg, edited) {
    const chat = msg.chat || {};
    if (chat.type !== 'group' && chat.type !== 'supergroup') return; // private chats: silence

    const admins = await adminIds(env, chat.id);
    // Only a group the publisher runs. Anyone can add a bot to a group; it
    // keeps nobody else's.
    if (!admins || !admins.includes(Number(env.ADMIN_ID))) return;
    await rememberGroup(env, chat.id);

    const del = () => tg(env, 'deleteMessage', { chat_id: chat.id, message_id: msg.message_id });

    // /report works for everyone, admins included, any hour.
    if (!edited && isReportCommand(msg.text)) {
        // As a reply, the reported message goes to the publisher; on its own
        // («/report درود»), the command itself is the message for the admins.
        // Either way the publisher also gets the reporter's own words.
        const target = msg.reply_to_message;
        const reportedId = target ? target.message_id : msg.message_id;
        await tg(env, 'sendMessage', {
            chat_id: env.ADMIN_ID,
            text: TEXT.reportCommand + '\n' + messageLink(chat, reportedId),
            disable_web_page_preview: true,
        });
        if (target) {
            await tg(env, 'forwardMessage', {
                chat_id: env.ADMIN_ID, from_chat_id: chat.id, message_id: target.message_id,
            });
        }
        // Forwarded before it is deleted: the reporter's note travels too.
        await tg(env, 'forwardMessage', {
            chat_id: env.ADMIN_ID, from_chat_id: chat.id, message_id: msg.message_id,
        });
        await notice(env, chat.id, 'reported', TEXT.reported, msg.from);
        await del();
        return;
    }

    // The group's own voice: its admins, an admin posting as the group, and
    // the linked channel's posts.
    const fromAdmin = msg.from && admins.includes(msg.from.id);
    const asGroup = msg.sender_chat && msg.sender_chat.id === chat.id;
    if (fromAdmin || asGroup || msg.is_automatic_forward) return;
    // Service messages (someone joined, the title changed) are left alone.
    const hasContent = msg.text != null || msg.caption != null || msg.photo || msg.video
        || msg.document || msg.sticker || msg.animation || msg.voice || msg.audio
        || msg.video_note || msg.poll || msg.contact || msg.location || msg.venue || msg.dice;
    if (!hasContent) return;

    if (!edited && isQuietTime(new Date((msg.date || 0) * 1000 || Date.now()))) {
        await del();
        await notice(env, chat.id, 'quiet', TEXT.quiet, msg.from);
        return;
    }
    if (!edited && forwardVerdict(msg, env.ALLOWED_CHANNEL) === 'block') {
        await del();
        await notice(env, chat.id, 'forward', TEXT.forward, msg.from);
        return;
    }
    if (linkVerdict(msg, env.ALLOWED_CHANNEL) === 'block') {
        await del();
        await notice(env, chat.id, 'link', TEXT.link, msg.from);
    }
}

function sameSecret(a, b) {
    a = String(a || '');
    b = String(b || '');
    if (!a || a.length !== b.length) return false;
    let diff = 0;
    for (let i = 0; i < a.length; i++) diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
    return diff === 0;
}

export default {
    async fetch(request, env) {
        const url = new URL(request.url);

        if (url.pathname === '/tg' && request.method === 'POST') {
            if (!sameSecret(request.headers.get('x-telegram-bot-api-secret-token'), env.WEBHOOK_SECRET)) {
                return new Response('forbidden', { status: 403 });
            }
            let update;
            try { update = await request.json(); } catch { return new Response('ok'); }
            try {
                if (update.message) await handleMessage(env, update.message, false);
                else if (update.edited_message) await handleMessage(env, update.edited_message, true);
            } catch (err) {
                console.log('update failed: ' + err);
            }
            // Old notices also go whenever anything happens in the group, so
            // they do not depend on the minute timer alone.
            try { await removeDueNotices(env); } catch (err) { console.log('cleanup failed: ' + err); }
            return new Response('ok');
        }

        // One-time setup, opened once by the publisher in a browser.
        if (url.pathname === '/setup') {
            if (!sameSecret(url.searchParams.get('key'), env.WEBHOOK_SECRET)) {
                return new Response('forbidden', { status: 403 });
            }
            const hook = await tg(env, 'setWebhook', {
                url: url.origin + '/tg',
                secret_token: env.WEBHOOK_SECRET,
                allowed_updates: ['message', 'edited_message'],
                drop_pending_updates: true,
            });
            const commands = await tg(env, 'setMyCommands', {
                commands: [{ command: 'report', description: TEXT.reportCommand }],
                scope: { type: 'all_group_chats' },
            });
            const ok = hook.ok && commands.ok;
            return new Response(ok ? 'OK' : 'FAILED: ' + JSON.stringify({ hook, commands }), {
                status: ok ? 200 : 500,
                headers: { 'content-type': 'text/plain; charset=utf-8' },
            });
        }

        return new Response('not found', { status: 404 });
    },

    async scheduled(event, env, ctx) {
        ctx.waitUntil((async () => {
            await removeDueNotices(env);
        })());
    },
};
