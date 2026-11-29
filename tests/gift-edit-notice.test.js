'use strict';

const test = require('node:test');
const assert = require('node:assert');
const fs = require('node:fs');
const path = require('node:path');

const WORKER = path.join(__dirname, '..', 'asb-backend', 'src', 'index.js');
const WORK_SLUG = 'sample-work';
const WORK_TITLE = 'Sample Work';
const CREATOR_NAME = 'Sample Creator';
const USER_ID = '11111111-1111-4111-8111-111111111111';
const GIFT_CODE = 'GIFT-2345-6789';
const CREATOR_CHAT = '9000';
const BUY_BOT_TOKEN = 'buy-bot';
const CREATOR_BOT_TOKEN = 'creator-bot';

const json = (body, status = 200) => new Response(JSON.stringify(body), {
    status,
    headers: { 'Content-Type': 'application/json' }
});

const loadWorker = () => {
    const src = fs.readFileSync(WORKER, 'utf8')
        .replace(/^import .*$/gm, '')
        .replace(/export class /g, 'class ')
        .replace('export default {', 'const worker = {');
    const factory = new Function(
        'DurableObject', 'renderAdminNotice', 'isTwinRename',
        src + '\nreturn worker;'
    );
    return factory(
        class { constructor(ctx, env) { this.ctx = ctx; this.env = env; } },
        () => ({}),
        () => false
    );
};

const worker = loadWorker();

const baseGift = () => ({
    id: 'gift-id',
    code: GIFT_CODE,
    order_id: null,
    content_slug: WORK_SLUG,
    tier: 'base',
    currency: 'toman',
    amount: 0,
    sender_user_id: USER_ID,
    sender_name: CREATOR_NAME,
    recipient_name: 'Sample Recipient',
    recipient_email: null,
    message: 'Sample note',
    is_publisher_gift: false,
    status: 'pending',
    redeemed_by: null,
    redeemed_at: null,
    created_at: '2026-11-24T00:00:00.000Z',
    card_theme: 'night',
    source: 'creator',
    edited_at: null,
    revoked_at: null
});

const withScenario = async (options, run) => {
    let current = { ...baseGift(), ...(options.gift || {}) };
    const store = new Map([
        ['books:meta', [{ slug: WORK_SLUG, title: WORK_TITLE, author: CREATOR_NAME, translator: '', cover: '' }]],
        ['buy:chat:main', 'office-main'],
        ['buy:chat:accounting', 'office-accounting']
    ]);
    if (options.giftState) store.set(`creator:gift:${CREATOR_CHAT}`, JSON.stringify(options.giftState));
    const telegram = [];
    const events = [];
    const waits = [];
    const env = {
        BOT_TOKEN: 'test-bot',
        CHAT_ID: '1',
        BUY_BOT_TOKEN,
        CREATOR_BOT_TOKEN,
        CREATOR_BOT_WEBHOOK_SECRET: 'creator-test-secret',
        SUPABASE_URL: 'https://supa.test',
        SUPABASE_ANON_KEY: 'anon',
        SUPABASE_SERVICE_KEY: 'service',
        ASB_DATA: {
            async get(key, opts = {}) {
                if (!store.has(key)) return null;
                const value = store.get(key);
                return opts.type === 'json' && typeof value === 'string' ? JSON.parse(value) : value;
            },
            async put(key, value) { store.set(key, value); },
            async delete(key) { store.delete(key); }
        }
    };
    const fakeFetch = async (input, init = {}) => {
        const raw = String(input);
        const parsed = new URL(raw);
        const method = String(init.method || 'GET').toUpperCase();
        const body = init.body == null ? null : JSON.parse(init.body);
        if (parsed.hostname === 'api.telegram.org') {
            const parts = parsed.pathname.split('/');
            telegram.push({ token: parts[1].replace(/^bot/, ''), action: parts[2], payload: body });
            return json({ ok: true, result: {} });
        }
        if (parsed.pathname === '/auth/v1/user') return json({ id: USER_ID, email: 'reader@example.test' });
        if (parsed.pathname === '/rest/v1/site_admins') return json([]);
        if (parsed.pathname === '/rest/v1/creator_accounts') return json([{ creator_name: CREATOR_NAME }]);
        if (parsed.pathname === '/rest/v1/work_creators') {
            return json([{ slug: WORK_SLUG, title: WORK_TITLE, author: CREATOR_NAME, translator: '', cover: '' }]);
        }
        if (parsed.pathname === '/rest/v1/premium_contents') return json([{ slug: WORK_SLUG }]);
        if (parsed.pathname === '/rest/v1/creators') return json([{ full_name: CREATOR_NAME, card_number: null }]);
        if (parsed.pathname === '/rest/v1/gift_codes') {
            if (method === 'GET') {
                const filter = parsed.searchParams.get('code');
                const wanted = filter && filter.startsWith('eq.') ? filter.slice(3) : filter;
                return json(wanted && wanted !== current.code ? [] : [current]);
            }
            if (method === 'PATCH') {
                current = { ...current, ...body };
                return json([current]);
            }
            if (method === 'POST') {
                current = { ...body, id: 'new-gift-id', code: GIFT_CODE, status: 'pending' };
                return json([current], 201);
            }
        }
        if (parsed.pathname === '/rest/v1/orders' && method === 'POST') {
            return json([{ ...body, id: 'order-id' }], 201);
        }
        if (parsed.pathname === '/rest/v1/order_items' && method === 'POST') return json({}, 201);
        if (parsed.pathname === '/rest/v1/gift_events' && method === 'POST') {
            events.push(body);
            return json({}, 201);
        }
        return json([]);
    };
    const post = async (pathname, body) => {
        const request = new Request(`https://www.asbpub.ir${pathname}`, {
            method: 'POST',
            headers: { 'Authorization': 'Bearer test-token', 'Content-Type': 'application/json' },
            body: JSON.stringify(body)
        });
        const response = await worker.fetch(request, env, { waitUntil(promise) { waits.push(promise); } });
        await Promise.allSettled(waits.splice(0));
        return { status: response.status, data: await response.json().catch(() => null) };
    };
    const postCreator = async (update) => {
        const request = new Request('https://www.asbpub.ir/webhook/creator', {
            method: 'POST',
            headers: { 'X-Telegram-Bot-Api-Secret-Token': 'creator-test-secret', 'Content-Type': 'application/json' },
            body: JSON.stringify(update)
        });
        const response = await worker.fetch(request, env, { waitUntil(promise) { waits.push(promise); } });
        await Promise.allSettled(waits.splice(0));
        return { status: response.status, data: await response.text() };
    };
    const originalFetch = globalThis.fetch;
    globalThis.fetch = fakeFetch;
    try {
        return await run({
            post,
            postCreator,
            telegram,
            events,
            gift: () => current,
            officeMessages: () => telegram.filter(call => call.token === BUY_BOT_TOKEN && call.action === 'sendMessage'),
            creatorMessages: () => telegram.filter(call => call.token === CREATOR_BOT_TOKEN && call.action === 'sendMessage')
        });
    } finally {
        globalThis.fetch = originalFetch;
    }
};

const assertOfficeEditNotice = (scenario) => {
    const messages = scenario.officeMessages();
    assert.deepStrictEqual(messages.map(message => message.payload.chat_id), ['office-main', 'office-accounting']);
    for (const message of messages) {
        assert.match(message.payload.text, /کارت هدیه‌ی «Sample Work» را ویرایش کرد\./);
        assert.match(message.payload.text, /<code>GIFT-2345-6789<\/code>/);
        assert.ok(!message.payload.text.includes('Sample Recipient'));
        assert.ok(!message.payload.text.includes('Sample note'));
    }
};

test('a creator changing only the card colour gets a confirmation but sends no office notice', async () => {
    await withScenario({ giftState: { step: 'edit-theme', code: GIFT_CODE } }, async scenario => {
        const response = await scenario.postCreator({
            callback_query: {
                id: 'callback-1',
                data: 'CGT:blue',
                message: { message_id: 11, chat: { id: CREATOR_CHAT }, text: 'colour picker' },
                from: { id: 1 }
            }
        });
        assert.strictEqual(response.status, 200);
        assert.strictEqual(scenario.gift().card_theme, 'blue');
        assert.deepStrictEqual(scenario.officeMessages(), []);
        assert.strictEqual(scenario.creatorMessages().length, 1);
        assert.match(scenario.creatorMessages()[0].payload.text, /^✅ رنگ کارت تغییر کرد\./);
        assert.strictEqual(scenario.events.length, 1);
        assert.strictEqual(scenario.events[0].action, 'edited');
        assert.strictEqual(scenario.events[0].detail, 'رنگ کارت');
    });
});

test('creator recipient-name and note edits still send the existing office notice', async () => {
    const cases = [
        { fields: { recipientName: 'Another Recipient' }, detail: 'نام گیرنده' },
        { fields: { message: 'Another note' }, detail: 'یادداشت' }
    ];
    for (const item of cases) {
        await withScenario({}, async scenario => {
            const response = await scenario.post('/api/gift/update', { code: GIFT_CODE, ...item.fields });
            assert.strictEqual(response.status, 200);
            assertOfficeEditNotice(scenario);
            assert.strictEqual(scenario.events.length, 1);
            assert.strictEqual(scenario.events[0].detail, item.detail);
        });
    }
});

test('a colour change combined with a recipient-name change still notifies the office', async () => {
    await withScenario({}, async scenario => {
        const response = await scenario.post('/api/gift/update', {
            code: GIFT_CODE,
            recipientName: 'Another Recipient',
            cardTheme: 'red'
        });
        assert.strictEqual(response.status, 200);
        assertOfficeEditNotice(scenario);
        assert.strictEqual(scenario.events[0].detail, 'نام گیرنده، رنگ کارت');
    });
});

test('a reader changing only their own card colour sends no office notice', async () => {
    await withScenario({ gift: { source: 'user', sender_name: 'Sample Reader' } }, async scenario => {
        const response = await scenario.post('/api/gift/update', { code: GIFT_CODE, cardTheme: 'paper' });
        assert.strictEqual(response.status, 200);
        assert.strictEqual(scenario.gift().card_theme, 'paper');
        assert.deepStrictEqual(scenario.officeMessages(), []);
        assert.strictEqual(scenario.events[0].actor_role, 'user');
        assert.strictEqual(scenario.events[0].detail, 'رنگ کارت');
    });
});

test('creator gift issuance still sends the existing office notice', async () => {
    await withScenario({}, async scenario => {
        const response = await scenario.post('/api/gift/instant', {
            slug: WORK_SLUG,
            recipientName: 'Sample Recipient',
            recipientEmail: '',
            giftMessage: '',
            cardTheme: 'paper'
        });
        assert.strictEqual(response.status, 200);
        assert.strictEqual(response.data.giftCode, GIFT_CODE);
        const messages = scenario.officeMessages();
        assert.deepStrictEqual(messages.map(message => message.payload.chat_id), ['office-main', 'office-accounting']);
        for (const message of messages) {
            assert.match(message.payload.text, /کارت هدیه‌ی «Sample Work» را صادر کرد\./);
            assert.match(message.payload.text, /<code>GIFT-2345-6789<\/code>/);
        }
        assert.strictEqual(scenario.events[0].action, 'issued');
    });
});

test('creator gift revocation still sends the existing office notice', async () => {
    await withScenario({}, async scenario => {
        const response = await scenario.post('/api/gift/revoke', { code: GIFT_CODE });
        assert.strictEqual(response.status, 200);
        assert.strictEqual(scenario.gift().status, 'revoked');
        const messages = scenario.officeMessages();
        assert.deepStrictEqual(messages.map(message => message.payload.chat_id), ['office-main', 'office-accounting']);
        for (const message of messages) {
            assert.match(message.payload.text, /کارت هدیه‌ی «Sample Work» را لغو کرد\./);
            assert.match(message.payload.text, /<code>GIFT-2345-6789<\/code>/);
        }
        assert.strictEqual(scenario.events[0].action, 'revoked');
    });
});
