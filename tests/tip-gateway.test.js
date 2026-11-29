'use strict';

/* Support for the people behind a free work (worker: /api/tip/init and the
   BitPay callback). The harness is the one bitpay-gateway.test.js uses, cut to
   what a tip touches: the gateway, the work lookup, the tips table, the ledger
   and the creators' bot. */

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

const WORKER = path.join(__dirname, '..', 'asb-backend', 'src', 'index.js');
const API_KEY = 'k'.repeat(52);
const SLUG = 'a-free-work';
const USER = { id: '11111111-1111-4111-8111-111111111111', email: 'reader@example.test' };
const AMOUNT = 50000;               // toman
const RIAL = AMOUNT * 10;

const loadWorker = () => {
    const src = fs.readFileSync(WORKER, 'utf8')
        .replace(/^import .*$/gm, '')
        .replace(/export class /g, 'class ')
        .replace('export default {', 'const worker = {');
    const factory = new Function(
        'DurableObject', 'renderAdminNotice', 'isTwinRename', 'isFirstNamingRename',
        src + '\nreturn worker;'
    );
    return factory(class { constructor(ctx, env) { this.ctx = ctx; this.env = env; } }, () => ({}), () => false, () => false);
};

const makeKV = (seed = {}) => {
    const map = new Map(Object.entries(seed).map(([k, v]) => [k, String(v)]));
    return {
        map,
        async get(key) { return map.has(key) ? map.get(key) : null; },
        async put(key, value) { map.set(key, String(value)); },
        async delete(key) { map.delete(key); }
    };
};

const json = (body, status = 200) => new Response(JSON.stringify(body), {
    status, headers: { 'Content-Type': 'application/json' }
});

const eq = (params, key) => {
    const value = params.get(key);
    return value && value.startsWith('eq.') ? value.slice(3) : null;
};

const makeBackend = (options = {}) => {
    const state = { tips: [], ledger: [], telegram: [], bitpay: {}, deleted: [], seq: 0, ledgerFailures: options.ledgerFailures || 0 };
    const work = options.work === undefined
        ? { slug: SLUG, title: 'A Free Work', author: 'A. Author', translator: 'T. Translator', is_premium: false }
        : options.work;
    const verify = options.verify || (() => ({ status: 1, amount: RIAL }));

    const fetchImpl = async (input, init = {}) => {
        const url = new URL(String(input));
        const method = String(init.method || 'GET').toUpperCase();
        const params = url.searchParams;
        const requestBody = typeof init.body === 'string' ? init.body : '';

        if (url.hostname === 'bitpay.ir') {
            const fields = new URLSearchParams(requestBody);
            state.bitpay[url.pathname] = (state.bitpay[url.pathname] || 0) + 1;
            if (url.pathname === '/payment/gateway-send') {
                state.lastSend = fields;
                return new Response('4242', { status: 200 });
            }
            if (url.pathname === '/payment/gateway-result-second') {
                state.lastVerify = fields;
                return json(verify(fields, state));
            }
            return json({});
        }

        if (url.hostname === 'api.telegram.org') {
            const bot = (url.pathname.match(/^\/bot([^/]+)\/sendMessage$/) || [])[1] || '';
            let payload = {};
            try { payload = JSON.parse(requestBody); } catch (e) { payload = { raw: requestBody }; }
            const homes = { 'buy-bot': ['555', '666'], 'creator-bot': ['creator-chat'], 'notice-bot': ['1', 'notice-chat', 'admin-chat'] };
            if (!(homes[bot] || []).includes(String(payload.chat_id))) return json({ ok: false }, 400);
            state.telegram.push({ ...payload, bot });
            return json({ ok: true });
        }

        if (url.pathname === '/auth/v1/user') return json(USER);
        if (url.pathname === '/rest/v1/site_admins') return json([]);
        if (url.pathname === '/rest/v1/work_creators') return json(work ? [work] : []);
        if (url.pathname === '/rest/v1/creators') return json([{ telegram_user_id: 'creator-chat' }]);

        if (url.pathname === '/rest/v1/tips') {
            if (method === 'POST') {
                const row = JSON.parse(requestBody);
                if (state.tips.some(t => t.gateway_trans_id === row.gateway_trans_id)) return json([]);
                const made = { ...row, id: 'tip-' + (++state.seq) };
                state.tips.push(made);
                return json([made], 201);
            }
            if (method === 'DELETE') {
                const id = eq(params, 'id');
                state.deleted.push(id);
                state.tips = state.tips.filter(t => t.id !== id);
                return json({});
            }
            if (method === 'PATCH') {
                const id = eq(params, 'id');
                const row = state.tips.find(t => t.id === id);
                if (row) Object.assign(row, JSON.parse(requestBody));
                return json({});
            }
        }
        if (url.pathname === '/rest/v1/royalty_ledger') {
            if (state.ledgerFailures > 0) { state.ledgerFailures -= 1; return json({ message: 'boom' }, 500); }
            state.ledger.push(JSON.parse(requestBody));
            return json({}, 201);
        }
        return json({});
    };
    return { state, fetchImpl };
};

const world = (options = {}) => {
    const backend = makeBackend(options);
    const kv = makeKV(options.kv === undefined ? { 'pay:gateway:bitpay': 'all' } : options.kv);
    const env = {
        BOT_TOKEN: 'notice-bot', CHAT_ID: '1', NOTICE_CHAT_ID: 'notice-chat', ADMIN_CHAT_ID: 'admin-chat',
        BUY_BOT_TOKEN: 'buy-bot', BUY_BOT_WEBHOOK_SECRET: 'hook-secret', CREATOR_BOT_TOKEN: 'creator-bot',
        SUPABASE_URL: 'https://supa.test', SUPABASE_ANON_KEY: 'anon', SUPABASE_SERVICE_KEY: 'service',
        BITPAY_API: API_KEY, ASB_DATA: kv
    };
    const send = async (request) => {
        const pending = [];
        const original = globalThis.fetch;
        globalThis.fetch = backend.fetchImpl;
        try {
            const res = await loadWorker().fetch(request, env, { waitUntil(p) { pending.push(p); } });
            if (pending.length) await Promise.allSettled(pending);
            return res;
        } finally {
            globalThis.fetch = original;
        }
    };
    return { backend, kv, env, send };
};

const ip = (n = 7) => ({ 'CF-Connecting-IP': `203.0.113.${n}` });

const postTip = (w, body = {}, { auth = true, ipn = 7 } = {}) => w.send(new Request('https://www.asbpub.ir/api/tip/init', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', ...(auth ? { Authorization: 'Bearer test-token' } : {}), ...ip(ipn) },
    body: JSON.stringify({ slug: SLUG, amount: AMOUNT, name: 'Dear Reader', note: 'Thank you <3', returnTo: `/main/${SLUG}/`, ...body })
}));

const getCallback = (w, params, ipn = 7) => w.send(new Request(
    'https://www.asbpub.ir/api/payment/bitpay/callback?' + new URLSearchParams(params),
    { headers: ip(ipn), redirect: 'manual' }
));

/* ------------------------------------------------------------------------- */

test('TIP-01 a signed-out call, a small amount and an unknown work are refused before the gateway', async () => {
    const w = world();
    assert.equal((await postTip(w, {}, { auth: false })).status, 401);
    assert.equal((await postTip(w, { amount: 19999 }, { ipn: 8 })).status, 400);
    assert.equal((await postTip(w, { amount: 'abc' }, { ipn: 9 })).status, 400);
    const none = world({ work: null });
    assert.equal((await postTip(none)).status, 400);
    assert.equal(w.backend.state.bitpay['/payment/gateway-send'], undefined);
    assert.equal(none.backend.state.bitpay['/payment/gateway-send'], undefined);
});

test('TIP-02 a paid work cannot be supported this way', async () => {
    const w = world({ work: { slug: SLUG, title: 'Paid', author: 'A', translator: null, is_premium: true } });
    const res = await postTip(w);
    assert.equal(res.status, 400);
    assert.equal((await res.json()).error, 'not_supported');
    assert.equal(w.backend.state.bitpay['/payment/gateway-send'], undefined);
});

test('TIP-03 with the gateway switched off nothing is sent to BitPay', async () => {
    const w = world({ kv: {} });
    const data = await (await postTip(w)).json();
    assert.equal(data.fallback, 'off');
    assert.equal(w.backend.state.bitpay['/payment/gateway-send'], undefined);
});

test('TIP-11 with purchases held back for admins, any signed-in reader can still tip through the gateway', async () => {
    const w = world({ kv: { 'pay:gateway:bitpay': 'admins' } });
    const res = await postTip(w);
    const data = await res.json();
    assert.equal(res.status, 200);
    assert.match(String(data.url), /4242/);
    assert.equal(w.backend.state.bitpay['/payment/gateway-send'], 1);
});

test('TIP-04 init asks BitPay for the amount in rial and keeps the tip in KV only', async () => {
    const w = world();
    const data = await (await postTip(w)).json();
    assert.equal(data.url, 'https://bitpay.ir/payment/gateway-4242-get');
    assert.equal(w.backend.state.lastSend.get('amount'), String(RIAL));
    assert.equal(w.backend.state.lastSend.get('redirect'), 'https://asbpub.ir/api/payment/bitpay/callback');
    const record = JSON.parse(w.kv.map.get('pay:bp:id:4242'));
    assert.equal(record.tip.slug, SLUG);
    assert.equal(record.tip.payee, 'T. Translator');
    assert.equal(record.tip.payeeRole, 'مترجم');
    assert.equal(record.tip.note, 'Thank you <3');
    assert.equal(w.backend.state.tips.length, 0, 'nothing is booked before the money is confirmed');
});

test('TIP-05 a confirmed tip is booked: half to the translator, half to the publisher, the note to the creator', async () => {
    const w = world();
    await postTip(w);
    const res = await getCallback(w, { trans_id: '777', id_get: '4242' });
    assert.equal(res.status, 302);
    assert.equal(res.headers.get('Location'), `/main/${SLUG}/?tip=thanks`);

    const [tip] = w.backend.state.tips;
    assert.equal(tip.amount, AMOUNT);
    assert.equal(tip.creator_amount, 25000);
    assert.equal(tip.publisher_amount, 25000);
    assert.equal(tip.payee_name, 'T. Translator');
    assert.equal(tip.gateway_trans_id, '777');
    assert.equal(tip.creator_told, true);

    const [line] = w.backend.state.ledger;
    assert.equal(line.tip_id, tip.id);
    assert.equal(line.order_id, null);
    assert.equal(line.share_percent, 50);
    assert.equal(line.creator_amount, 25000);
    assert.equal(line.creator_amount + line.publisher_amount, line.order_amount);
    assert.equal(line.currency, 'toman');

    const told = w.backend.state.telegram.filter(m => m.bot === 'creator-bot');
    assert.equal(told.length, 1);
    assert.match(told[0].text, /Thank you &lt;3/, 'the note is escaped for Telegram');
    assert.match(told[0].text, /^🎉 <b>حمایت جدید!<\/b>\nDear Reader از «A Free Work» حمایت کرد\.\n💰 سهم شما از این حمایت .+ تومان است\.\n\nممنون که اثرتان را رایگان در اختیار ما گذاشته‌اید\. 💛\n\nپیام کاربر برای شما:\n<i>Thank you &lt;3<\/i>$/);

    const office = w.backend.state.telegram.filter(m => m.bot === 'buy-bot' || m.bot === 'notice-bot');
    assert.ok(office.some(m => /^🎉 .+ از «A Free Work» حمایت کرد\.\n💰 مبلغ حمایت: .+ تومان\n🐎 سهم نشر اسب: .+\n✍️ سهم پدیدآورنده \(T\. Translator\): .+\n\n💬 متن پیام او:\nThank you <3$/.test(m.text)), 'the office hears who, how much and the note');
});

test('TIP-10 a reader who left no name or note is "کاربری" and the message has no note lines', async () => {
    const w = world();
    await postTip(w, { name: '', note: '' });
    await getCallback(w, { trans_id: '778', id_get: '4242' });
    const [told] = w.backend.state.telegram.filter(m => m.bot === 'creator-bot');
    assert.match(told.text, /^🎉 <b>حمایت جدید!<\/b>\nکاربری از «A Free Work» حمایت کرد\.\n💰 سهم شما/);
    assert.doesNotMatch(told.text, /پیام کاربر برای شما/);
    assert.match(told.text, /گذاشته‌اید\. 💛$/, 'without a note the message ends at the thanks');
});

test('TIP-06 the same callback twice books once', async () => {
    const w = world();
    await postTip(w);
    await getCallback(w, { trans_id: '777', id_get: '4242' });
    await getCallback(w, { trans_id: '777', id_get: '4242' });
    assert.equal(w.backend.state.tips.length, 1);
    assert.equal(w.backend.state.ledger.length, 1);
    assert.equal(w.backend.state.telegram.filter(m => m.bot === 'creator-bot').length, 1);
});

test('TIP-07 an amount that does not match books nothing', async () => {
    const w = world({ verify: () => ({ status: 1, amount: RIAL - 10 }) });
    await postTip(w);
    const res = await getCallback(w, { trans_id: '777', id_get: '4242' });
    assert.equal(res.headers.get('Location'), `/main/${SLUG}/`);
    assert.equal(w.backend.state.tips.length, 0);
    assert.equal(w.backend.state.ledger.length, 0);
});

test('TIP-08 a failed ledger line takes the tip back so the next callback can finish the job', async () => {
    const w = world({ ledgerFailures: 1 });
    await postTip(w);
    const first = await getCallback(w, { trans_id: '777', id_get: '4242' });
    assert.equal(first.headers.get('Location'), `/main/${SLUG}/`);
    assert.equal(w.backend.state.tips.length, 0);
    assert.equal(w.backend.state.deleted.length, 1);

    /* The callback has a one-a-minute brake per address; a later retry
       comes from after it, which another address stands in for here. */
    const second = await getCallback(w, { trans_id: '777', id_get: '4242' }, 8);
    assert.equal(second.headers.get('Location'), `/main/${SLUG}/?tip=thanks`);
    assert.equal(w.backend.state.tips.length, 1);
    assert.equal(w.backend.state.ledger.length, 1);
});

test('TIP-09 a work with only an author pays the author', async () => {
    const w = world({ work: { slug: SLUG, title: 'Own Work', author: 'O. Author', translator: null, is_premium: false } });
    await postTip(w);
    await getCallback(w, { trans_id: '778', id_get: '4242' });
    assert.equal(w.backend.state.tips[0].payee_name, 'O. Author');
    assert.equal(w.backend.state.tips[0].payee_role, 'نویسنده');
});
