'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { callInit } = require('./worker-init-harness');

const SLUG = 'the-work';
const AMOUNT = 92500;

const pending = (slug, code, amount = AMOUNT) => ({
    id: 'order-' + code,
    order_code: code,
    total_amount: amount,
    provider: 'telegram',
    order_items: [{ content_slug: slug }]
});

const reuseQuery = (queries) => queries.find(q => q.method === 'GET'
    && new URL(q.url).pathname === '/rest/v1/orders');

test('the reuse query filters the embedded order item by the requested slug', async () => {
    const { queries } = await callInit({ orders: [pending(SLUG, 'BUY-the-work-USER01-1111')] });
    const query = reuseQuery(queries);
    assert.ok(query, 'expected a pending-order lookup');
    const expected = 'order_items.content_slug=eq.' + encodeURIComponent(SLUG);
    assert.ok(query.url.includes(expected), query.url);
    assert.equal(new URL(query.url).searchParams.get('order_items.content_slug'), 'eq.' + SLUG);
});

test('a pending order for another work with the same amount is not reused', async () => {
    const other = 'BUY-other-work-USER01-2222';
    const { data, orderInserts, itemInserts } = await callInit({
        orders: [pending('other-work', other)]
    });
    assert.notEqual(data.trackingCode, other);
    assert.equal(orderInserts.length, 1);
    assert.equal(itemInserts[0].content_slug, SLUG);
});

test('a pending order for the same work and amount is still reused', async () => {
    const same = 'BUY-the-work-USER01-3333';
    const { data, orderInserts } = await callInit({ orders: [pending(SLUG, same)] });
    assert.equal(data.trackingCode, same);
    assert.equal(orderInserts.length, 0);
});

test('a gift never reuses a pending order', async () => {
    const same = 'BUY-the-work-USER01-4444';
    const { data, queries, orderInserts } = await callInit({
        orders: [pending(SLUG, same)],
        body: { isGift: true, senderName: 'کاربر نمونه', recipientName: 'گیرنده نمونه' }
    });
    assert.notEqual(data.trackingCode, same);
    assert.equal(orderInserts.length, 1);
    assert.equal(reuseQuery(queries), undefined);
});

test('the embedded slug filter is URL-encoded', async () => {
    const slug = 'work & more';
    const same = 'BUY-work-more-USER01-5555';
    const { queries } = await callInit({ slug, orders: [pending(slug, same)] });
    const query = reuseQuery(queries);
    assert.ok(query, 'expected a pending-order lookup');
    assert.ok(query.url.includes('order_items.content_slug=eq.work%20%26%20more'), query.url);
});
