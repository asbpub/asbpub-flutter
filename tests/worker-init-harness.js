'use strict';

const fs = require('node:fs');
const path = require('node:path');

const WORKER = path.join(__dirname, '..', 'asb-backend', 'src', 'index.js');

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

const json = (body, status = 200) => new Response(JSON.stringify(body), {
    status,
    headers: { 'Content-Type': 'application/json' }
});

const makeKV = () => ({
    async get() { return null; },
    async put() { },
    async delete() { }
});

const callInit = async (options = {}) => {
    const { slug = 'the-work', body = {}, orders = [], price = {} } = options;
    const queries = [];
    const orderInserts = [];
    const itemInserts = [];
    const user = { id: '11111111-1111-4111-8111-111111111111', email: 'reader@example.test' };
    const slugIn = (url) => {
        const value = new URL(url).searchParams.get('order_items.content_slug');
        return value && value.startsWith('eq.') ? value.slice(3) : value;
    };

    const fakeFetch = async (input, init = {}) => {
        const raw = String(input);
        const parsed = new URL(raw);
        const method = String(init.method || 'GET').toUpperCase();
        queries.push({ method, url: raw });
        if (parsed.pathname === '/auth/v1/user') return json(user);
        if (parsed.pathname === '/rest/v1/premium_contents') {
            return json([{
                price: 92500, special_price: 0, paypal_price_eur_cents: 0,
                special_paypal_price_eur_cents: 0, price_eur_cents: 0, ...price
            }]);
        }
        if (parsed.pathname === '/rest/v1/entitlements') return json([]);
        if (parsed.pathname === '/rest/v1/site_admins') return json([]);
        if (parsed.pathname === '/rest/v1/orders' && method === 'GET') {
            const wanted = slugIn(raw);
            return json(wanted
                ? orders.filter(o => (o.order_items || []).some(i => i.content_slug === wanted))
                : orders);
        }
        if (parsed.pathname === '/rest/v1/orders' && method === 'POST') {
            const row = JSON.parse(init.body);
            orderInserts.push(row);
            return json([{ ...row, id: 'new-order-id' }], 201);
        }
        if (parsed.pathname === '/rest/v1/order_items' && method === 'POST') {
            const row = JSON.parse(init.body);
            itemInserts.push(row);
            return json({}, 201);
        }
        return json({});
    };

    const env = {
        BOT_TOKEN: 'test-bot', CHAT_ID: '1',
        SUPABASE_URL: 'https://supa.test',
        SUPABASE_ANON_KEY: 'anon', SUPABASE_SERVICE_KEY: 'service',
        BUY_BOT_TOKEN: 'buy-bot', FALLBACK_CARD: '6037000000000000',
        ASB_DATA: makeKV()
    };
    const ctx = { waitUntil() { } };
    const originalFetch = globalThis.fetch;
    globalThis.fetch = fakeFetch;
    try {
        const request = new Request('https://www.asbpub.ir/api/payment/init', {
            method: 'POST',
            headers: { 'Content-Type': 'application/json', 'Authorization': 'Bearer test-token' },
            body: JSON.stringify({
                slug, type: 'telegram', contentType: 'story',
                buyerName: 'کاربر نمونه', tier: 'base', workTitle: 'اثر نمونه', ...body
            })
        });
        const response = await loadWorker().fetch(request, env, ctx);
        const data = await response.json().catch(() => ({}));
        return { response, data, queries, orderInserts, itemInserts };
    } finally {
        globalThis.fetch = originalFetch;
    }
};

module.exports = { callInit };
