'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { pathToFileURL } = require('node:url');

const ROOT = path.join(__dirname, '..');
const ENTRY = path.join(ROOT, 'asb-guard', 'index.mjs');
const CONFIG = path.join(ROOT, 'asb-guard', 'wrangler.toml');
const load = () => import(pathToFileURL(ENTRY).href);

// A Date at a given Tehran wall-clock time (UTC+03:30).
const tehran = (h, m) => new Date(Date.UTC(2026, 10, 19, h, m) - 210 * 60 * 1000);

test('guard is its own Worker and carries no site secrets', () => {
    const config = fs.readFileSync(CONFIG, 'utf8');
    assert.match(config, /^name = "asb-guard"$/m);
    assert.match(config, /^main = "index\.mjs"$/m);
    assert.doesNotMatch(config, /SUPABASE|SERVICE_KEY|CREATOR_BOT|BUY_BOT/);
    const code = fs.readFileSync(ENTRY, 'utf8');
    assert.doesNotMatch(code, /SUPABASE|SERVICE_KEY|CREATOR_BOT_TOKEN|BUY_BOT_TOKEN/);
});

test('quiet hours run from 01:00 to 06:00 Tehran time', async () => {
    const { isQuietTime } = await load();
    assert.equal(isQuietTime(tehran(0, 59)), false);
    assert.equal(isQuietTime(tehran(1, 0)), true);
    assert.equal(isQuietTime(tehran(3, 30)), true);
    assert.equal(isQuietTime(tehran(5, 59)), true);
    assert.equal(isQuietTime(tehran(6, 0)), false);
    assert.equal(isQuietTime(tehran(23, 30)), false);
});

test('forwards: other channels blocked, ours and the linked channel allowed', async () => {
    const { forwardVerdict } = await load();
    const fromChannel = (username) => ({ forward_origin: { type: 'channel', chat: { type: 'channel', username } } });
    assert.equal(forwardVerdict(fromChannel('someone_else'), 'asbpub'), 'block');
    assert.equal(forwardVerdict(fromChannel('AsbPub'), '@asbpub'), 'allow');
    assert.equal(forwardVerdict(fromChannel(undefined), 'asbpub'), 'block');
    assert.equal(forwardVerdict({ ...fromChannel('x'), is_automatic_forward: true }, 'asbpub'), 'allow');
    assert.equal(forwardVerdict({ forward_origin: { type: 'user', sender_user: { id: 1 } } }, 'asbpub'), 'allow');
    assert.equal(forwardVerdict({ forward_from_chat: { type: 'channel', username: 'x' } }, 'asbpub'), 'block');
    assert.equal(forwardVerdict({ text: 'سلام' }, 'asbpub'), 'allow');
    // No channel configured yet: every channel forward is blocked.
    assert.equal(forwardVerdict(fromChannel('asbpub'), ''), 'block');
});

test('links: only asbpub.ir and our own channel pass', async () => {
    const { linkVerdict, isOurLink } = await load();
    const msg = (text) => {
        const entities = [];
        const re = /\S+\.\S+/g;
        let m;
        while ((m = re.exec(text))) entities.push({ type: 'url', offset: m.index, length: m[0].length });
        return { text, entities };
    };
    assert.equal(linkVerdict(msg('سلام، بخوانید asbpub.ir/main/x'), 'asbpub'), 'allow');
    assert.equal(linkVerdict(msg('https://www.asbpub.ir/library.html'), 'asbpub'), 'allow');
    assert.equal(linkVerdict(msg('https://t.me/asbpub/12'), 'asbpub'), 'allow');
    assert.equal(linkVerdict(msg('https://t.me/other/12'), 'asbpub'), 'block');
    assert.equal(linkVerdict(msg('example.com'), 'asbpub'), 'block');
    assert.equal(linkVerdict(msg('https://asbpub.ir.evil.com/'), 'asbpub'), 'block');
    assert.equal(linkVerdict({ text: 'این‌جا', entities: [{ type: 'text_link', offset: 0, length: 5, url: 'https://evil.example' }] }, 'asbpub'), 'block');
    assert.equal(linkVerdict({ caption: 'x', caption_entities: [{ type: 'text_link', offset: 0, length: 1, url: 'https://asbpub.ir' }] }, 'asbpub'), 'allow');
    assert.equal(linkVerdict({ text: 'بدون لینک' }, 'asbpub'), 'allow');
    assert.equal(isOurLink('not a url at all', 'asbpub'), false);
});

test('/report is recognised with or without the bot name', async () => {
    const { isReportCommand } = await load();
    assert.equal(isReportCommand('/report'), true);
    assert.equal(isReportCommand('/report@asb_guard_bot'), true);
    assert.equal(isReportCommand('/report لطفاً'), true);
    assert.equal(isReportCommand('/reporter'), false);
    assert.equal(isReportCommand('report'), false);
});

test('the words are exactly the approved ones', async () => {
    const { TEXT } = await load();
    assert.equal(TEXT.forward, 'لطفاً از کانال‌های دیگر در این گروه مطلبی بازفرست نکنید. 💛');
    assert.equal(TEXT.link, 'فقط لینک‌های نشر اسب را می‌توانید ارسال کنید. 💛');
    assert.equal(TEXT.quiet, 'اکنون زمان خاموشی گروه است. لطفاً پیام‌های خود را از ساعت ۶ صبح تا ۱ بامداد بفرستید. 💛');
    assert.equal(TEXT.reported, 'پیام شما برای مدیرها فرستاده شد. 💛');
    assert.equal(TEXT.reportCommand, 'گزارش');
});

// --- The Worker end to end, with Telegram and KV stood in for ---------------

function harness({ admins = [100, 1], index = [] } = {}) {
    const store = new Map();
    const calls = [];
    const env = {
        BOT_TOKEN: 'T', WEBHOOK_SECRET: 's3cret', ADMIN_ID: '100',
        ALLOWED_CHANNEL: 'asbpub', SITE_ORIGIN: 'https://www.asbpub.ir',
        GUARD_KV: {
            async get(k, type) { const v = store.get(k); return v == null ? null : (type === 'json' ? JSON.parse(v) : v); },
            async put(k, v) { store.set(k, v); },
        },
    };
    let nextId = 500;
    global.fetch = async (url, init) => {
        url = String(url);
        if (url.endsWith('/search.json')) return { ok: true, json: async () => index };
        const method = url.split('/').pop();
        const body = init && init.body ? JSON.parse(init.body) : {};
        calls.push({ method, body });
        if (method === 'getChatAdministrators') return { json: async () => ({ ok: true, result: admins.map((id) => ({ user: { id } })) }) };
        if (method === 'sendMessage') return { json: async () => ({ ok: true, result: { message_id: nextId++ } }) };
        return { json: async () => ({ ok: true, result: true }) };
    };
    return { env, calls, store };
}

const group = { id: -1001234, type: 'supergroup', title: 'گروه' };
const daytime = Math.floor(tehran(14, 0).getTime() / 1000);
const night = Math.floor(tehran(3, 0).getTime() / 1000);

async function send(worker, env, message, secret = 's3cret') {
    return worker.fetch(new Request('https://g.example/tg', {
        method: 'POST',
        headers: { 'x-telegram-bot-api-secret-token': secret, 'content-type': 'application/json' },
        body: JSON.stringify({ message }),
    }), env);
}
const methods = (calls) => calls.filter((c) => c.method !== 'getChatAdministrators').map((c) => c.method);
const sent = (calls) => calls.filter((c) => c.method !== 'getChatAdministrators');

test('a forward from another channel is deleted with the gentle notice', async () => {
    const { default: worker, TEXT } = await load();
    const { env, calls } = harness();
    await send(worker, env, { message_id: 7, date: daytime, chat: group, from: { id: 55 }, text: 'x',
        forward_origin: { type: 'channel', chat: { type: 'channel', username: 'other' } } });
    assert.deepEqual(methods(calls), ['deleteMessage', 'sendMessage']);
    assert.equal(calls.find((c) => c.method === 'sendMessage').body.text, TEXT.forward);
});

test('admins, the linked channel, plain and service messages are left alone', async () => {
    const { default: worker } = await load();
    const { env, calls } = harness();
    const fwd = { forward_origin: { type: 'channel', chat: { type: 'channel', username: 'other' } } };
    await send(worker, env, { message_id: 1, date: daytime, chat: group, from: { id: 1 }, text: 'x', ...fwd });
    await send(worker, env, { message_id: 2, date: night, chat: group, from: { id: 1 }, text: 'شب' });
    await send(worker, env, { message_id: 3, date: daytime, chat: group, from: { id: 777000 }, text: 'x', is_automatic_forward: true, ...fwd });
    await send(worker, env, { message_id: 4, date: daytime, chat: group, from: { id: 55 }, text: 'سلام به همه' });
    await send(worker, env, { message_id: 5, date: night, chat: group, from: { id: 55 }, new_chat_members: [{ id: 9 }] });
    assert.deepEqual(methods(calls), []);
});

test('a group the publisher does not run is ignored', async () => {
    const { default: worker } = await load();
    const { env, calls } = harness({ admins: [2, 3] });
    await send(worker, env, { message_id: 1, date: night, chat: group, from: { id: 55 }, text: 'x' });
    assert.deepEqual(methods(calls), []);
});

test('quiet hours: the message goes, one notice for several messages', async () => {
    const { default: worker, TEXT } = await load();
    const { env, calls } = harness();
    await send(worker, env, { message_id: 1, date: night, chat: group, from: { id: 55 }, text: 'a' });
    await send(worker, env, { message_id: 2, date: night, chat: group, from: { id: 55 }, text: 'b' });
    assert.deepEqual(methods(calls), ['deleteMessage', 'sendMessage', 'deleteMessage']);
    assert.equal(calls.find((c) => c.method === 'sendMessage').body.text, TEXT.quiet);
});

test('a foreign link is deleted; an asbpub link stays', async () => {
    const { default: worker, TEXT } = await load();
    const { env, calls } = harness();
    await send(worker, env, { message_id: 1, date: daytime, chat: group, from: { id: 55 }, text: 'asbpub.ir/x', entities: [{ type: 'url', offset: 0, length: 11 }] });
    assert.deepEqual(methods(calls), []);
    await send(worker, env, { message_id: 2, date: daytime, chat: group, from: { id: 55 }, text: 'evil.com', entities: [{ type: 'url', offset: 0, length: 8 }] });
    assert.deepEqual(methods(calls), ['deleteMessage', 'sendMessage']);
    assert.equal(calls.find((c) => c.method === 'sendMessage').body.text, TEXT.link);
});

test('/report sends the message to the publisher and thanks the reporter', async () => {
    const { default: worker, TEXT } = await load();
    const { env, calls } = harness();
    await send(worker, env, { message_id: 9, date: daytime, chat: group, from: { id: 55 }, text: '/report',
        reply_to_message: { message_id: 8, chat: group } });
    const c = sent(calls);
    assert.deepEqual(c.map((x) => x.method), ['sendMessage', 'forwardMessage', 'forwardMessage', 'sendMessage', 'deleteMessage']);
    assert.equal(c[0].body.chat_id, '100');
    assert.equal(c[0].body.text, 'گزارش\nhttps://t.me/c/1234/8');
    assert.equal(c[1].body.message_id, 8);
    assert.equal(c[3].body.text, TEXT.reported);
    assert.equal(c[4].body.message_id, 9);
});

test('/report with a note and no reply still reaches the publisher', async () => {
    const { default: worker, TEXT } = await load();
    const { env, calls } = harness();
    await send(worker, env, { message_id: 12, date: daytime, chat: group, from: { id: 55, first_name: 'علی' }, text: '/report درود' });
    const c = sent(calls);
    assert.deepEqual(c.map((x) => x.method), ['sendMessage', 'forwardMessage', 'sendMessage', 'deleteMessage']);
    assert.equal(c[0].body.chat_id, '100');
    assert.equal(c[1].body.chat_id, '100');
    assert.equal(c[1].body.message_id, 12);
    assert.equal(c[2].body.text, '<a href="tg://user?id=55">علی</a>، ' + TEXT.reported);
    assert.equal(c[2].body.parse_mode, 'HTML');
});

test('notices name the sender; a name cannot inject markup', async () => {
    const { default: worker, TEXT, mentionPrefix } = await load();
    const { env, calls } = harness();
    await send(worker, env, { message_id: 1, date: daytime, chat: group, from: { id: 55, first_name: 'سارا' }, text: 'evil.com', entities: [{ type: 'url', offset: 0, length: 8 }] });
    const n = calls.find((c) => c.method === 'sendMessage');
    assert.equal(n.body.text, '<a href="tg://user?id=55">سارا</a>، ' + TEXT.link);
    assert.equal(mentionPrefix({ id: 1, first_name: '<b>x</b>' }), '<a href="tg://user?id=1">&lt;b&gt;x&lt;/b&gt;</a>، ');
    assert.equal(mentionPrefix({ id: 1 }), '');
});

test('two people breaking a rule at once each get their own notice', async () => {
    const { default: worker } = await load();
    const { env, calls } = harness();
    await send(worker, env, { message_id: 1, date: night, chat: group, from: { id: 55 }, text: 'a' });
    await send(worker, env, { message_id: 2, date: night, chat: group, from: { id: 56 }, text: 'b' });
    assert.equal(calls.filter((c) => c.method === 'sendMessage').length, 2);
});

test('an old notice is removed when the next update arrives, timer or not', async () => {
    const { default: worker } = await load();
    const h = harness();
    h.store.set('pending', JSON.stringify([{ chat: group.id, msg: 77, kind: 'link', user: 55, at: Date.now() - 90000 }]));
    await send(worker, h.env, { message_id: 3, date: daytime, chat: group, from: { id: 55 }, text: 'سلام' });
    const d = h.calls.filter((c) => c.method === 'deleteMessage');
    assert.deepEqual(d.map((c) => c.body.message_id), [77]);
    assert.equal(h.store.get('pending'), '[]');
});

test('a webhook call without the secret is refused', async () => {
    const { default: worker } = await load();
    const { env, calls } = harness();
    const res = await send(worker, env, { message_id: 1, date: night, chat: group, from: { id: 55 }, text: 'x' }, 'wrong');
    assert.equal(res.status, 403);
    assert.deepEqual(calls, []);
});

test('notices remove themselves after a minute; new works are not announced', async () => {
    const { default: worker } = await load();
    const index = [{ title: 'قدیمی', author: 'الف', translator: '', url: '/main/a' }];
    const h = harness({ index });
    const run = async (ms) => {
        const jobs = [];
        await worker.scheduled({ scheduledTime: ms }, h.env, { waitUntil: (p) => jobs.push(p) });
        await Promise.all(jobs);
    };
    h.store.set('groups', JSON.stringify([group.id]));
    h.store.set('pending', JSON.stringify([{ chat: group.id, msg: 42, kind: 'quiet', at: Date.now() - 61000 }]));
    await run(Date.UTC(2026, 10, 19, 10, 20));
    assert.deepEqual(h.calls.map((c) => c.method), ['deleteMessage']);
    assert.equal(h.calls[0].body.message_id, 42);
    index.push({ title: 'تازه', author: 'ب', translator: 'پ', url: '/main/b' });
    await run(Date.UTC(2026, 10, 19, 10, 30)); // the publisher posts new works himself
    assert.equal(h.calls.filter((c) => c.method === 'sendMessage').length, 0);
});
