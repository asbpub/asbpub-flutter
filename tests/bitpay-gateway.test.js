'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

const WORKER = path.join(__dirname, '..', 'asb-backend', 'src', 'index.js');
const API_KEY = 'k'.repeat(52);
const SLUG = 'the-work';
const PRICE = 92500;          // toman, what premium_contents.price holds
const RIAL = 925000;          // what BitPay must be asked for
const USER = { id: '11111111-1111-4111-8111-111111111111', email: 'reader@example.test' };
const CALLBACK = 'https://asbpub.ir/api/payment/bitpay/callback';

/* The two formatters the office messages are read through, copied from the
   worker on purpose: the tests compare whole messages, not fragments. */
const faMoney = (n) => String(Math.round(Number(n) || 0))
    .replace(/\B(?=(\d{3})+(?!\d))/g, '٬')
    .replace(/\d/g, d => '۰۱۲۳۴۵۶۷۸۹'[d]);
const depositSuffix = (code) => {
    let h = 0;
    for (const ch of String(code)) h = (h * 31 + ch.charCodeAt(0)) % 9973;
    return 100 + (h % 900);
};

/* The worker is one big module with a default export; the harness strips the
   imports and the DurableObject base so the fetch handler can run under node. */
const loadWorker = () => {
    const src = fs.readFileSync(WORKER, 'utf8')
        .replace(/^import .*$/gm, '')
        .replace(/export class /g, 'class ')
        .replace('export default {', 'const worker = {');
    const factory = new Function(
        'DurableObject', 'renderAdminNotice', 'isTwinRename', 'isFirstNamingRename',
        src + '\nreturn worker;'
    );
    return factory(
        class { constructor(ctx, env) { this.ctx = ctx; this.env = env; } },
        () => ({}),
        () => false,
        () => false
    );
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

const list = (params, key) => {
    const value = params.get(key);
    const m = value && value.match(/^in\.\((.*)\)$/);
    return m ? m[1].split(',').map(s => s.trim()) : null;
};

const makeBackend = (options = {}) => {
    const state = {
        orders: [],
        gifts: [],
        entitlements: [],
        ledger: [],
        telegram: [],
        bitpay: {},
        calls: [],
        seq: 0
    };
    const send = options.send || (() => ({ ok: true, text: '4242' }));
    const verify = options.verify || (() => ({ status: 1, amount: RIAL, factorId: '1' }));

    const filterOrders = (params) => {
        const id = eq(params, 'id');
        const userId = eq(params, 'user_id');
        const status = eq(params, 'status');
        const provider = eq(params, 'provider');
        const wantedSlug = eq(params, 'order_items.content_slug');
        return state.orders.filter(o =>
            (!id || o.id === id)
            && (!userId || o.user_id === userId)
            && (!status || o.status === status)
            && (!provider || o.provider === provider)
            && (!wantedSlug || (o.order_items || []).some(i => i.content_slug === wantedSlug)));
    };

    const patchOrders = (params, patch) => {
        const id = eq(params, 'id');
        const statusEq = eq(params, 'status');
        const statusIn = list(params, 'status');
        return state.orders.filter(o => {
            if (id && o.id !== id) return false;
            if (statusEq && o.status !== statusEq) return false;
            if (statusIn && !statusIn.includes(o.status)) return false;
            return true;
        }).map(o => {
            Object.assign(o, patch);
            return o;
        });
    };

    const fetchImpl = async (input, init = {}) => {
        const raw = String(input);
        const url = new URL(raw);
        const method = String(init.method || 'GET').toUpperCase();
        const params = url.searchParams;
        const requestBody = typeof init.body === 'string' ? init.body : '';
        state.calls.push({ method, url: raw });

        if (url.hostname === 'bitpay.ir') {
            const fields = new URLSearchParams(requestBody);
            state.bitpay[url.pathname] = (state.bitpay[url.pathname] || 0) + 1;
            if (url.pathname === '/payment/gateway-send') {
                state.lastSend = fields;
                const answer = send(fields, state);
                return new Response(String(answer.text), { status: answer.ok === false ? 500 : 200 });
            }
            if (url.pathname === '/payment/gateway-result-second') {
                state.lastVerify = fields;
                const answer = verify(fields, state);
                if (answer && answer.throw) throw new Error('timeout');
                return json(answer, answer && answer.ok === false ? 500 : 200);
            }
            return json({});
        }

        if (url.hostname === 'api.telegram.org') {
            /* Which bot carried the message matters: the office, the creator
               and the buyer each have one, and a sale message is only the
               creator's if it rode the creators bot. Telegram refuses a send
               from a bot that is not in the chat, so the harness refuses it
               too -- a message the office would never see must not count as
               delivered here. */
            const bot = (url.pathname.match(/^\/bot([^/]+)\/sendMessage$/) || [])[1] || '';
            let payload = null;
            try { payload = JSON.parse(requestBody); } catch (e) { payload = { raw: requestBody }; }
            const homes = {
                'buy-bot': ['555', '666'],
                'creator-bot': ['creator-chat'],
                'notice-bot': ['1', 'notice-chat', 'admin-chat']
            };
            const atHome = (homes[bot] || []).includes(String(payload.chat_id));
            if (!atHome) return json({ ok: false, description: 'Bad Request: chat not found' }, 400);
            state.telegram.push({ ...payload, bot });
            return json({ ok: true });
        }

        if (url.pathname === '/auth/v1/user') return json(USER);
        if (url.pathname.startsWith('/auth/v1/admin/users/')) {
            return json(options.authUser || { email: USER.email });
        }
        if (url.pathname === '/rest/v1/premium_contents') {
            return json([{
                price: PRICE, special_price: 0, paypal_price_eur_cents: 0,
                special_paypal_price_eur_cents: 0, price_eur_cents: 0, ...(options.price || {})
            }]);
        }
        if (url.pathname === '/rest/v1/site_admins') return json(options.admins || []);
        if (url.pathname === '/rest/v1/entitlements') {
            if (method === 'GET') {
                const userId = eq(params, 'user_id');
                return json(state.entitlements.filter(e => !userId || e.user_id === userId));
            }
            const row = JSON.parse(requestBody);
            state.entitlements.push(row);
            return json(row, 201);
        }
        if (url.pathname === '/rest/v1/orders') {
            if (method === 'GET') return json(filterOrders(params));
            if (method === 'POST') {
                const row = JSON.parse(requestBody);
                const full = { ...row, id: 'order-' + (++state.seq), order_items: [] };
                state.orders.push(full);
                return json([full], 201);
            }
            if (method === 'PATCH') {
                const rows = patchOrders(params, JSON.parse(requestBody));
                return json(rows);
            }
        }
        if (url.pathname === '/rest/v1/order_items') {
            const row = JSON.parse(requestBody);
            const order = state.orders.find(o => o.id === row.order_id);
            if (order) order.order_items = [{ content_slug: row.content_slug }];
            return json({}, 201);
        }
        if (url.pathname === '/rest/v1/gift_codes') {
            if (method === 'GET') {
                const orderId = eq(params, 'order_id');
                return json(state.gifts.filter(g => !orderId || g.order_id === orderId));
            }
            const row = JSON.parse(requestBody);
            if (state.gifts.some(g => g.order_id === row.order_id)) {
                return json({ message: 'duplicate key value' }, 409);
            }
            const made = { ...row, id: 'gift-' + state.gifts.length, code: row.code || 'GIFT-AAAA-BBBB' };
            state.gifts.push(made);
            return json([made], 201);
        }
        if (url.pathname === '/rest/v1/work_creators') {
            return json([{ slug: SLUG, title: 'The Work', author: 'A. Author', translator: null, creator_share: 50 }]);
        }
        if (url.pathname === '/rest/v1/royalty_ledger') {
            state.ledger.push(JSON.parse(requestBody));
            return json({}, 201);
        }
        if (url.pathname === '/rest/v1/creators') return json([{ telegram_user_id: 'creator-chat' }]);
        if (url.pathname === '/rest/v1/profiles') {
            return json(options.profileName === null ? [] : [{ full_name: options.profileName === undefined ? 'Test Reader' : options.profileName }]);
        }
        return json({});
    };

    return { state, fetchImpl };
};

const makeEnv = (kv, overrides = {}) => ({
    BOT_TOKEN: 'notice-bot',
    CHAT_ID: '1',
    NOTICE_CHAT_ID: 'notice-chat',
    ADMIN_CHAT_ID: 'admin-chat',
    BUY_BOT_TOKEN: 'buy-bot',
    BUY_BOT_WEBHOOK_SECRET: 'hook-secret',
    CREATOR_BOT_TOKEN: 'creator-bot',
    SUPABASE_URL: 'https://supa.test',
    SUPABASE_ANON_KEY: 'anon',
    SUPABASE_SERVICE_KEY: 'service',
    FALLBACK_CARD: '6037000000000000',
    BITPAY_API: API_KEY,
    ASB_DATA: kv,
    ...overrides
});

const world = (options = {}) => {
    const backend = makeBackend(options);
    const kv = makeKV(options.kv || {});
    const env = makeEnv(kv, options.env || {});
    const send = async (request) => {
        const pending = [];
        const original = globalThis.fetch;
        globalThis.fetch = backend.fetchImpl;
        try {
            const res = await loadWorker().fetch(request, env, { waitUntil(p) { pending.push(p); } });
            /* The office messages are scheduled, not awaited, by the worker.
               The test waits for them the way the runtime would. */
            if (pending.length) await Promise.allSettled(pending);
            return res;
        } finally {
            globalThis.fetch = original;
        }
    };
    return { backend, kv, env, send };
};

const ip = (n = 7) => ({ 'CF-Connecting-IP': `203.0.113.${n}` });

const postInit = (w, body = {}, ipn = 7) => w.send(new Request('https://www.asbpub.ir/api/payment/init', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', Authorization: 'Bearer test-token', ...ip(ipn) },
    body: JSON.stringify({
        slug: SLUG, type: 'bitpay', contentType: 'story', tier: 'base',
        buyerName: 'Test Buyer', workTitle: 'The Work', ...body
    })
}));

const getCallback = (w, params, ipn = 7) => w.send(new Request(
    'https://www.asbpub.ir/api/payment/bitpay/callback?' + new URLSearchParams(params),
    { headers: ip(ipn) }
));

const seedOrder = (w, patch = {}) => {
    const order = {
        id: 'order-seed', order_code: 'BUY-the-work-USER01-0001', user_id: USER.id,
        total_amount: PRICE, status: 'pending_payment', provider: 'bitpay',
        order_items: [{ content_slug: SLUG }], ...patch
    };
    w.backend.state.orders.push(order);
    return order;
};

const kvRecord = (w, idGet) => {
    const raw = w.kv.map.get('pay:bp:id:' + idGet);
    return raw ? JSON.parse(raw) : null;
};

/* ------------------------------------------------------------------------- */

test('BITPAY-01 the switch is off by default and no order is made', async () => {
    const w = world();
    const res = await postInit(w);
    const data = await res.json();
    assert.equal(res.status, 200);
    assert.equal(data.fallback, 'manual');
    assert.equal(w.backend.state.orders.length, 0);
    assert.equal(w.backend.state.bitpay['/payment/gateway-send'], undefined);
});

test('BITPAY-02 unknown switch values mean off', async () => {
    for (const value of ['on', 'yes', 'ALL', '']) {
        const w = world({ kv: { 'pay:gateway:bitpay': value } });
        const data = await (await postInit(w)).json();
        assert.equal(data.fallback, 'manual', `switch value ${JSON.stringify(value)}`);
        assert.equal(w.backend.state.orders.length, 0);
    }
});

test('BITPAY-03 admins mode refuses a reader; an admin never reaches the gateway', async () => {
    const reader = world({ kv: { 'pay:gateway:bitpay': 'admins' }, admins: [] });
    const refused = await (await postInit(reader)).json();
    assert.equal(refused.fallback, 'manual');
    assert.equal(reader.backend.state.bitpay['/payment/gateway-send'], undefined);

    /* Two guards older than the gateway sit in front of it for a site admin:
       a self-purchase is refused with 409 because the admin already reads the
       work, and a gift is issued free by the admin-gift branch. So the admins
       value can only ever matter for an account that is NOT on the site-admin
       list -- which is exactly the publisher's second account, not his admin
       one. Both facts are pinned here so the report can say so plainly. */
    const own = world({ kv: { 'pay:gateway:bitpay': 'admins' }, admins: [{ email: USER.email }] });
    const ownAnswer = await postInit(own);
    assert.equal(ownAnswer.status, 409, 'a site admin already owns the work');
    assert.equal(own.backend.state.bitpay['/payment/gateway-send'], undefined);

    const adminGift = world({ kv: { 'pay:gateway:bitpay': 'admins' }, admins: [{ email: USER.email }] });
    const giftData = await (await postInit(adminGift, {
        isGift: true, senderName: 'Test Sender', recipientName: 'Test Recipient'
    })).json();
    assert.equal(giftData.provider, 'admin');
    assert.ok(giftData.giftCode, 'the admin gift is issued free, not sold');
    assert.equal(adminGift.backend.state.bitpay['/payment/gateway-send'], undefined);
});

test('BITPAY-04 all mode sends exactly api, amount, redirect and factorId', async () => {
    const w = world({ kv: { 'pay:gateway:bitpay': 'all' } });
    const res = await postInit(w, { returnTo: '/main/short-story/single/x/the-work' });
    const data = await res.json();
    assert.equal(res.status, 200);
    assert.equal(data.url, 'https://bitpay.ir/payment/gateway-4242-get');
    assert.equal(data.provider, 'bitpay');
    assert.equal(data.trackingCode, w.backend.state.orders[0].order_code);

    const sent = w.backend.state.lastSend;
    assert.deepEqual([...sent.keys()].sort(), ['amount', 'api', 'factorId', 'redirect']);
    assert.equal(sent.get('api'), API_KEY);
    assert.equal(sent.get('amount'), String(RIAL));
    assert.equal(sent.get('redirect'), CALLBACK);
    assert.match(sent.get('factorId'), /^\d{1,9}$/);
    for (const field of ['name', 'email', 'description', 'mobileNum', 'cardNum']) {
        assert.equal(sent.get(field), null, field + ' must not travel to BitPay');
    }
    assert.equal(JSON.stringify(data).includes(API_KEY), false);

    const order = w.backend.state.orders[0];
    assert.equal(order.provider, 'bitpay');
    assert.equal(order.status, 'pending_payment');
    assert.equal(order.total_amount, PRICE);
    assert.equal(w.backend.state.telegram.length, 0, 'a gateway order must not ask the office to approve it');
});

test('BITPAY-05 an amount below the 5000 rial floor falls back without calling BitPay', async () => {
    const w = world({ kv: { 'pay:gateway:bitpay': 'all' }, price: { price: 400 } });
    const data = await (await postInit(w)).json();
    assert.equal(data.fallback, 'manual');
    assert.equal(data.reason, 'amount');
    assert.equal(w.backend.state.bitpay['/payment/gateway-send'], undefined);
    assert.equal(w.backend.state.orders.length, 0);
});

test('BITPAY-06 a missing or short API key turns the gateway off', async () => {
    for (const key of ['', 'short', 'k'.repeat(51), 'k'.repeat(53)]) {
        const w = world({ kv: { 'pay:gateway:bitpay': 'all' }, env: { BITPAY_API: key } });
        const data = await (await postInit(w)).json();
        assert.equal(data.fallback, 'manual', `key length ${key.length}`);
        assert.equal(w.backend.state.bitpay['/payment/gateway-send'], undefined);
    }
});

test('BITPAY-07 gateway errors fall back to the manual path and close the order', async () => {
    for (const code of ['-2', '-5']) {
        const w = world({
            kv: { 'pay:gateway:bitpay': 'all' },
            send: () => ({ ok: true, text: code })
        });
        const data = await (await postInit(w)).json();
        assert.equal(data.fallback, 'manual');
        assert.equal(data.reason, 'gateway');
        assert.equal(w.backend.state.orders[0].status, 'failed');
        assert.equal(w.backend.state.telegram.length, 0, 'no office alert for ' + code);
    }
});

test('BITPAY-08 error -4 falls back and alerts the office', async () => {
    const w = world({
        kv: { 'pay:gateway:bitpay': 'all' },
        send: () => ({ ok: true, text: '-4' })
    });
    const data = await (await postInit(w)).json();
    assert.equal(data.fallback, 'manual');
    assert.equal(w.backend.state.orders[0].status, 'failed');
    const alert = w.backend.state.telegram.find(m => String(m.text || '').includes('[BITPAY'));
    assert.ok(alert, 'the -4 must reach the office');
});

test('BITPAY-09 a gateway failure refunds the init brake for the manual retry', async () => {
    const w = world({
        kv: { 'pay:gateway:bitpay': 'all' },
        send: () => ({ ok: true, text: '-5' })
    });
    await postInit(w);
    assert.equal(w.kv.map.has('rl:payinit:203.0.113.7'), false);
    const manual = await postInit(w, { type: 'telegram' }, 7);
    const data = await manual.json();
    assert.ok(data.cardNumber, 'the manual path must still be reachable right away');
});

test('BITPAY-10 status 1 with the matching amount completes once', async () => {
    /* Both office chats are registered, as they are in production: the
       completion has to ride the bot those chats belong to, or Telegram
       refuses it and the office hears nothing at all. */
    const w = world({
        kv: {
            'pay:gateway:bitpay': 'all',
            'buy:chat:main': '555',
            'buy:chat:accounting': '666'
        }
    });
    await postInit(w);
    const order = w.backend.state.orders[0];

    const first = await getCallback(w, { trans_id: '111', id_get: '4242' });
    assert.equal(first.status, 302);
    assert.equal(order.status, 'completed');
    assert.equal(order.payment_reference, '111');
    assert.equal(w.backend.state.entitlements.length, 1);
    assert.equal(w.backend.state.ledger.length, 1);
    assert.equal(w.backend.state.bitpay['/payment/gateway-result-second'], 1);
    const doneText = '✅ سفارش با موفقیت به صورت خودکار تأیید شد و قفل اثر برای خریدار باز گردید.';
    const completions = () => w.backend.state.telegram.filter(m => m.text === doneText);
    assert.equal(completions().length, 2, 'both office chats hear the automatic completion once');
    assert.deepEqual(completions().map(m => String(m.chat_id)).sort(), ['555', '666']);
    assert.ok(completions().every(m => m.bot === 'buy-bot'),
        'the completion rides the billing bot that owns those chats');
    assert.equal(w.backend.state.telegram.some(m => m.text ===
        '✅ سفارش با موفقیت به صورت دستی تأیید شد و قفل اثر برای خریدار باز گردید.'), false,
        'the automatic lane never speaks the manual sentence');

    /* The same words the office's /approve sends a creator, from the same
       function (creditCreatorSale): the automatic completion is not a second
       kind of sale and must not grow a second message. */
    const creatorMessages = () => w.backend.state.telegram.filter(m => m.bot === 'creator-bot');
    assert.equal(creatorMessages().length, 1, 'the creator hears about the sale exactly once');
    assert.equal(creatorMessages()[0].chat_id, 'creator-chat');
    assert.equal(creatorMessages()[0].text,
        '🎉 <b>خرید جدید!</b>\n'
        + 'کاربری «The Work» را خرید.\n'
        + '💰 سهم شما از این فروش ۴۶٬۲۵۰ تومان است.\n\n'
        + 'ممنون که اثرتان را در اختیار ما گذاشته‌اید. 💛');
    assert.ok(!creatorMessages()[0].text.includes('Test Reader'),
        'the creator message never carries the buyer name');

    const second = await getCallback(w, { trans_id: '111', id_get: '4242' });
    assert.equal(second.status, 302);
    assert.equal(w.backend.state.entitlements.length, 1, 'a double callback grants nothing twice');
    assert.equal(w.backend.state.ledger.length, 1);
    assert.equal(w.backend.state.bitpay['/payment/gateway-result-second'], 1, 'the second callback must not re-verify');
    assert.equal(completions().length, 2, 'a double callback does not repeat the completion message');
    assert.equal(creatorMessages().length, 1, 'a double callback never sends the sale message twice');
});

test('BITPAY-11 status 11 unlocks only with proof', async () => {
    const noProof = world({
        kv: { 'pay:gateway:bitpay': 'all' },
        verify: () => ({ status: 11 })
    });
    await postInit(noProof);
    await getCallback(noProof, { trans_id: '111', id_get: '4242' });
    assert.equal(noProof.backend.state.orders[0].status, 'pending_payment');
    assert.equal(noProof.backend.state.entitlements.length, 0);
    assert.ok(noProof.backend.state.telegram.some(m => String(m.text || '').includes('[BITPAY')));

    const proofInRecord = world({
        kv: { 'pay:gateway:bitpay': 'all' },
        verify: () => ({ status: 11 })
    });
    await postInit(proofInRecord);
    const rec = kvRecord(proofInRecord, '4242');
    proofInRecord.kv.map.set('pay:bp:id:4242', JSON.stringify({ ...rec, verifiedOk: true }));
    await getCallback(proofInRecord, { trans_id: '111', id_get: '4242' });
    assert.equal(proofInRecord.backend.state.orders[0].status, 'completed');
    assert.equal(proofInRecord.backend.state.entitlements.length, 1);

    const proofInAnswer = world({
        kv: { 'pay:gateway:bitpay': 'all' },
        verify: () => ({ status: 11, amount: RIAL })
    });
    await postInit(proofInAnswer);
    await getCallback(proofInAnswer, { trans_id: '111', id_get: '4242' });
    assert.equal(proofInAnswer.backend.state.orders[0].status, 'completed');
    assert.equal(proofInAnswer.backend.state.entitlements.length, 1);
});

test('BITPAY-12 an amount mismatch never unlocks and alerts the office', async () => {
    const w = world({
        kv: { 'pay:gateway:bitpay': 'all' },
        verify: () => ({ status: 1, amount: RIAL - 1000 })
    });
    await postInit(w);
    await getCallback(w, { trans_id: '111', id_get: '4242' });
    assert.equal(w.backend.state.orders[0].status, 'pending_payment');
    assert.equal(w.backend.state.entitlements.length, 0);
    assert.ok(w.backend.state.telegram.some(m => String(m.text || '').includes('[BITPAY')));
    assert.equal(kvRecord(w, '4242').done, undefined);
});

test('BITPAY-13 an unknown id_get never calls BitPay', async () => {
    const w = world({ kv: { 'pay:gateway:bitpay': 'all' } });
    const res = await getCallback(w, { trans_id: '111', id_get: '999999' });
    assert.equal(res.status, 302);
    assert.equal(w.backend.state.bitpay['/payment/gateway-result-second'], undefined);
    assert.equal(w.backend.state.orders.length, 0);
});

test('BITPAY-14 a non-numeric id_get or trans_id is refused before any lookup', async () => {
    const w = world({ kv: { 'pay:gateway:bitpay': 'all' } });
    await postInit(w);
    const res = await getCallback(w, { trans_id: 'x', id_get: '4242' });
    assert.equal(res.status, 302);
    assert.equal(w.backend.state.bitpay['/payment/gateway-result-second'], undefined);
});

test('BITPAY-15 a verify timeout keeps trans_id and does not unlock', async () => {
    const w = world({
        kv: { 'pay:gateway:bitpay': 'all' },
        verify: () => ({ throw: true })
    });
    await postInit(w);
    const res = await getCallback(w, { trans_id: '111', id_get: '4242' });
    assert.equal(res.status, 302);
    assert.equal(w.backend.state.orders[0].status, 'pending_payment');
    assert.equal(w.backend.state.entitlements.length, 0);
    const rec = kvRecord(w, '4242');
    assert.equal(rec.transId, '111');
    assert.equal(rec.done, undefined);
});

test('BITPAY-16 returnTo only ever redirects inside the site', async () => {
    for (const evil of ['//evil.test/x', 'https://evil.test/x', '/\\evil.test', 'javascript:alert(1)']) {
        const w = world({ kv: { 'pay:gateway:bitpay': 'all' } });
        await postInit(w, { returnTo: evil });
        assert.equal(kvRecord(w, '4242').returnTo, '/', evil);
        const res = await getCallback(w, { trans_id: '111', id_get: '4242' });
        assert.equal(res.headers.get('location'), '/', evil);
    }

    const ok = world({ kv: { 'pay:gateway:bitpay': 'all' } });
    await postInit(ok, { returnTo: '/main/short-story/single/x/the-work' });
    const res = await getCallback(ok, { trans_id: '111', id_get: '4242' });
    assert.equal(res.headers.get('location'), '/main/short-story/single/x/the-work');
});

test('BITPAY-17 a gift completes into exactly one gift code', async () => {
    const w = world({ kv: { 'pay:gateway:bitpay': 'all' } });
    const init = await postInit(w, { isGift: true, senderName: 'Test Sender', recipientName: 'Test Recipient' });
    const data = await init.json();
    assert.ok(data.url, JSON.stringify(data));
    assert.equal(w.backend.state.orders[0].provider, 'bitpay');

    await getCallback(w, { trans_id: '111', id_get: '4242' });
    assert.equal(w.backend.state.orders[0].status, 'completed');
    assert.equal(w.backend.state.gifts.length, 1);
    assert.equal(w.backend.state.gifts[0].recipient_name, 'Test Recipient');
    assert.equal(w.backend.state.entitlements.length, 0, 'a gift opens nobody\'s own door');
    const giftCreatorMsg = w.backend.state.telegram.find(m => m.bot === 'creator-bot');
    assert.ok(giftCreatorMsg, 'the creator hears about the gift sale');
    assert.equal(giftCreatorMsg.text,
        '🎉 <b>هدیه خریداری شد!</b>\n'
        + 'کاربری «The Work» را به‌عنوان هدیه خرید.\n'
        + '💰 سهم شما از این فروش ۴۶٬۲۵۰ تومان است.\n\n'
        + 'ممنون که اثرتان را در اختیار ما گذاشته‌اید. 💛');

    await getCallback(w, { trans_id: '111', id_get: '4242' });
    assert.equal(w.backend.state.gifts.length, 1, 'a double callback must not mint a second code');
});

test('BITPAY-18 a gift with a mismatched amount mints nothing', async () => {
    const w = world({
        kv: { 'pay:gateway:bitpay': 'all' },
        verify: () => ({ status: 1, amount: RIAL + 5000 })
    });
    await postInit(w, { isGift: true, senderName: 'Test Sender', recipientName: 'Test Recipient' });
    await getCallback(w, { trans_id: '111', id_get: '4242' });
    assert.equal(w.backend.state.gifts.length, 0);
    assert.equal(w.backend.state.orders[0].status, 'pending_payment');
});

test('BITPAY-19 a gift follows the switch: off means the manual path', async () => {
    const w = world();
    const data = await (await postInit(w, { isGift: true, senderName: 'Test Sender', recipientName: 'Test Recipient' })).json();
    assert.equal(data.fallback, 'manual');
    assert.equal(w.backend.state.orders.length, 0);
    assert.equal(w.backend.state.bitpay['/payment/gateway-send'], undefined);
});

test('BITPAY-20 the manual telegram lane is unchanged', async () => {
    const w = world({ kv: { 'pay:gateway:bitpay': 'all' } });
    const res = await postInit(w, { type: 'telegram' });
    const data = await res.json();
    assert.equal(data.cardNumber, '6037000000000000');
    assert.equal(data.amount, PRICE);
    assert.ok(data.finalAmount - PRICE >= 100 && data.finalAmount - PRICE <= 999,
        'the manual deposit keeps its three digit suffix, saw ' + data.finalAmount);
    assert.equal(w.backend.state.bitpay['/payment/gateway-send'], undefined);
});

test('BITPAY-22 a pending gateway order does not turn the card lane into a question', async () => {
    const w = world({ kv: { 'pay:gateway:bitpay': 'all' } });
    seedOrder(w, { id: 'order-gateway-open', order_code: 'BUY-the-work-USER01-9001', provider: 'bitpay' });
    const data = await (await postInit(w, { type: 'telegram' })).json();
    assert.equal(data.needsDecision, undefined, 'the card lane does not ask about a gateway order');
    assert.equal(data.provider, 'telegram');
    assert.equal(data.cardNumber, '6037000000000000');
    assert.equal(w.backend.state.orders.length, 2, 'the card order is fresh, the gateway order stays put');
    assert.equal(w.backend.state.orders[1].provider, 'telegram');
});

test('BITPAY-21 /gateway changes the switch only from the office', async () => {
    const w = world({ kv: { 'buy:chat:main': '555', 'buy:chat:accounting': '666' } });
    const command = (chatId, text) => w.send(new Request('https://www.asbpub.ir/webhook/billing', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', 'X-Telegram-Bot-Api-Secret-Token': 'hook-secret' },
        body: JSON.stringify({ message: { chat: { id: chatId }, from: { id: 999 }, text } })
    }));

    await command(555, '/gateway all');
    assert.equal(w.kv.map.get('pay:gateway:bitpay'), 'all');

    await command(666, '/gateway admins');
    assert.equal(w.kv.map.get('pay:gateway:bitpay'), 'admins');

    await command(777, '/gateway all');
    assert.equal(w.kv.map.get('pay:gateway:bitpay'), 'admins', 'a stranger cannot move the switch');

    await command(555, '/gateway on');
    assert.equal(w.kv.map.get('pay:gateway:bitpay'), 'admins', 'an unknown mode changes nothing');
});

test('BITPAY-23 the automatic intent keeps the manual shape and changes three lines', async () => {
    const w = world({ kv: { 'pay:gateway:bitpay': 'all', 'buy:chat:main': '555' } });
    await postInit(w);
    const order = w.backend.state.orders[0];
    const intents = w.backend.state.telegram.filter(m => m.bot === 'buy-bot' && String(m.text || '').includes(order.order_code));
    assert.equal(intents.length, 1, 'the office hears one intent for the started order');
    const text = intents[0].text;
    const clock = (text.match(/🕐 ([^\n]*)\n/) || [])[1];
    const expected =
        '🛎 <b>Test Buyer قصد پرداخت دارد</b>\n\n' +
        '📚 اثر: <b>The Work</b>\n' +
        `💰 مبلغ: <b>${faMoney(PRICE)} تومان</b>\n` +
        '💳 شیوه‌ی پرداخت: <b>بیت‌پِی</b>\n' +
        `📧 ایمیل: <code>${USER.email}</code>\n` +
        `🔑 کد پیگیری: <code>${order.order_code}</code>\n` +
        `🕐 ${clock}\n` +
        '⏱ تأیید پرداخت‌ها خودکار است.\n\n' +
        `برای باز کردن قفل: <code>/approve ${order.order_code}</code>`;
    assert.equal(text, expected);
    assert.ok(!text.includes('با پسوند شناسایی'));
    assert.ok(!text.includes('از ساعت ۹ تا ۲۳'));
});

test('BITPAY-24 the manual intent message is byte-for-byte what it was', async () => {
    const w = world({ kv: { 'buy:chat:main': '555' } });
    await postInit(w, { type: 'telegram' });
    const order = w.backend.state.orders[0];
    const intent = w.backend.state.telegram.find(m => m.bot === 'buy-bot' && String(m.text || '').includes(order.order_code));
    assert.ok(intent, 'the manual lane still announces its intent');
    const clock = (intent.text.match(/🕐 ([^\n]*)\n/) || [])[1];
    const expected =
        '🛎 <b>Test Buyer قصد پرداخت دارد</b>\n\n' +
        '📚 اثر: <b>The Work</b>\n' +
        `💰 مبلغ: <b>${faMoney(PRICE + depositSuffix(order.order_code))} تومان</b> (مبلغ دقیق، با پسوند شناسایی)\n` +
        '💳 شیوه‌ی پرداخت: <b>کارت‌به‌کارت</b>\n' +
        `📧 ایمیل: <code>${USER.email}</code>\n` +
        `🔑 کد پیگیری: <code>${order.order_code}</code>\n` +
        `🕐 ${clock}\n` +
        '⏱ تأیید پرداخت‌ها از ساعت ۹ تا ۲۳ انجام می‌شود.\n\n' +
        `برای باز کردن قفل: <code>/approve ${order.order_code}</code>`;
    assert.equal(intent.text, expected);
});

test('BITPAY-25 the automatic intent names the buyer from their profile', async () => {
    /* The BitPay screen has no name field; the office still deserves a name.
       profiles.full_name is the one the rest of the ledger reads. */
    const named = world({ kv: { 'pay:gateway:bitpay': 'all', 'buy:chat:main': '555' } });
    await postInit(named, { buyerName: '' });
    const namedOrder = named.backend.state.orders[0];
    const namedIntent = named.backend.state.telegram.find(m =>
        m.bot === 'buy-bot' && String(m.text || '').includes(namedOrder.order_code));
    assert.ok(namedIntent, 'the automatic intent still arrives');
    assert.ok(namedIntent.text.startsWith('🛎 <b>Test Reader قصد پرداخت دارد</b>\n\n'),
        'the intent names the reader from profiles.full_name');

    const anonymous = world({
        kv: { 'pay:gateway:bitpay': 'all', 'buy:chat:main': '555' },
        profileName: null
    });
    await postInit(anonymous, { buyerName: '' });
    const anonOrder = anonymous.backend.state.orders[0];
    const anonIntent = anonymous.backend.state.telegram.find(m =>
        m.bot === 'buy-bot' && String(m.text || '').includes(anonOrder.order_code));
    assert.ok(anonIntent.text.startsWith('🛎 <b>کاربری قصد پرداخت دارد</b>\n\n'),
        'a profile with no name still falls back to کاربری');

    /* The manual lane keeps its own words: a receipt screen has a typed name,
       and the profile must not start speaking in its place. */
    const manual = world({ kv: { 'buy:chat:main': '555' } });
    await postInit(manual, { type: 'telegram', buyerName: '' });
    const manualOrder = manual.backend.state.orders[0];
    const manualIntent = manual.backend.state.telegram.find(m =>
        m.bot === 'buy-bot' && String(m.text || '').includes(manualOrder.order_code));
    assert.ok(manualIntent.text.startsWith('🛎 <b>کاربری قصد پرداخت دارد</b>\n\n'),
        'the manual intent is unchanged when no name was typed');
});

test('BITPAY-26 /approve answers with the manual confirmation sentence', async () => {
    const w = world({ kv: { 'buy:chat:main': '555' } });
    const order = seedOrder(w);

    const res = await w.send(new Request('https://www.asbpub.ir/webhook/billing', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', 'X-Telegram-Bot-Api-Secret-Token': 'hook-secret' },
        body: JSON.stringify({ message: { chat: { id: 555 }, from: { id: 999 }, text: `/approve ${order.order_code}` } })
    }));
    assert.equal(res.status, 200);
    assert.equal(order.status, 'completed');

    const manualText = '✅ سفارش با موفقیت به صورت دستی تأیید شد و قفل اثر برای خریدار باز گردید.';
    const replies = w.backend.state.telegram.filter(m => m.bot === 'buy-bot' && m.text === manualText);
    assert.equal(replies.length, 1, 'the office hears the manual confirmation once');
    assert.equal(String(replies[0].chat_id), '555');
    assert.equal(w.backend.state.telegram.some(m => m.text ===
        '✅ سفارش با موفقیت به صورت خودکار تأیید شد و قفل اثر برای خریدار باز گردید.'), false,
        'a hand approval never speaks the automatic sentence');
});

/* The office intent, for both lanes, from the same buyer account. The buyer's
   contact line is the only thing allowed to differ: email first, a phone only
   when there is no email, nothing when the account has neither. The rest of
   both messages is pinned to today's text. */
const intentPair = async (authUser) => {
    const auto = world({ kv: { 'pay:gateway:bitpay': 'all', 'buy:chat:main': '555' }, authUser });
    await postInit(auto);
    const manual = world({ kv: { 'buy:chat:main': '555' }, authUser });
    await postInit(manual, { type: 'telegram' });
    const pick = (w) => {
        const order = w.backend.state.orders[0];
        const msg = w.backend.state.telegram.find(m => m.bot === 'buy-bot' && String(m.text || '').includes(order.order_code));
        assert.ok(msg, 'both lanes still announce their intent');
        return { order, text: msg.text, state: w.backend.state };
    };
    return { auto: pick(auto), manual: pick(manual) };
};

const clockOf = (text) => {
    const clock = (text.match(/🕐 ([^\n]*)\n/) || [])[1];
    assert.ok(clock, 'the intent carries its clock line');
    return clock;
};

const autoIntent = (order, clock, contact) =>
    '🛎 <b>Test Buyer قصد پرداخت دارد</b>\n\n' +
    '📚 اثر: <b>The Work</b>\n' +
    `💰 مبلغ: <b>${faMoney(PRICE)} تومان</b>\n` +
    '💳 شیوه‌ی پرداخت: <b>بیت‌پِی</b>\n' +
    contact +
    `🔑 کد پیگیری: <code>${order.order_code}</code>\n` +
    `🕐 ${clock}\n` +
    '⏱ تأیید پرداخت‌ها خودکار است.\n\n' +
    `برای باز کردن قفل: <code>/approve ${order.order_code}</code>`;

const manualIntent = (order, clock, contact) =>
    '🛎 <b>Test Buyer قصد پرداخت دارد</b>\n\n' +
    '📚 اثر: <b>The Work</b>\n' +
    `💰 مبلغ: <b>${faMoney(PRICE + depositSuffix(order.order_code))} تومان</b> (مبلغ دقیق، با پسوند شناسایی)\n` +
    '💳 شیوه‌ی پرداخت: <b>کارت‌به‌کارت</b>\n' +
    contact +
    `🔑 کد پیگیری: <code>${order.order_code}</code>\n` +
    `🕐 ${clock}\n` +
    '⏱ تأیید پرداخت‌ها از ساعت ۹ تا ۲۳ انجام می‌شود.\n\n' +
    `برای باز کردن قفل: <code>/approve ${order.order_code}</code>`;

const PHONE = '+989000000000';
const EMAIL_LINE = `📧 ایمیل: <code>${USER.email}</code>\n`;

test('PHONE-01 an email account keeps the email line and never shows a phone', async () => {
    const both = await intentPair({ email: USER.email, phone: PHONE });
    assert.equal(both.auto.text, autoIntent(both.auto.order, clockOf(both.auto.text), EMAIL_LINE));
    assert.equal(both.manual.text, manualIntent(both.manual.order, clockOf(both.manual.text), EMAIL_LINE));
});

test('PHONE-02 a phone-only account gets the phone line in both intents, and only there', async () => {
    const phoneLine = `📱 شماره: <code>${PHONE}</code>\n`;
    const both = await intentPair({ phone: PHONE });
    assert.equal(both.auto.text, autoIntent(both.auto.order, clockOf(both.auto.text), phoneLine));
    assert.equal(both.manual.text, manualIntent(both.manual.order, clockOf(both.manual.text), phoneLine));
    for (const state of [both.auto.state, both.manual.state]) {
        const elsewhere = state.telegram.filter(m => m.bot !== 'buy-bot' && String(m.text || '').includes(PHONE));
        assert.equal(elsewhere.length, 0, 'the phone stays in the office intent');
    }
});

test('PHONE-03 an account with neither adds neither line and the rest is unchanged', async () => {
    const both = await intentPair({});
    assert.equal(both.auto.text, autoIntent(both.auto.order, clockOf(both.auto.text), ''));
    assert.equal(both.manual.text, manualIntent(both.manual.order, clockOf(both.manual.text), ''));
    for (const lane of [both.auto, both.manual]) {
        assert.equal(lane.text.includes('📧 ایمیل'), false);
        assert.equal(lane.text.includes('📱 شماره'), false);
    }
});
