'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { runEndpoint, queryOf } = require('./push-worker-harness');

const SUBSCRIBE = '/api/push/subscribe';
const UNSUBSCRIBE = '/api/push/unsubscribe';

const telegramCalls = (calls) => calls.filter(c => new URL(c.url).hostname === 'api.telegram.org');

const known = [{ user_id: 'user-1', fcm_token: 'known-token' }];

test('W1: unsubscribe with fcm_token deletes only that row for the caller', async () => {
    const { status, deleteCalls } = await runEndpoint(UNSUBSCRIBE, { fcm_token: 'token-a' });
    assert.equal(status, 200);
    assert.equal(deleteCalls.length, 1, 'expected exactly one DELETE');
    const query = queryOf(deleteCalls[0]);
    assert.equal(query.get('user_id'), 'eq.user-1');
    assert.equal(query.get('fcm_token'), 'eq.token-a');
});

test('W1: unsubscribe without fcm_token keeps the global delete path', async () => {
    const { status, deleteCalls } = await runEndpoint(UNSUBSCRIBE, {});
    assert.equal(status, 200);
    assert.equal(deleteCalls.length, 1);
    const query = queryOf(deleteCalls[0]);
    assert.equal(query.get('user_id'), 'eq.user-1');
    assert.equal(query.get('fcm_token'), null);
});

test('W1: unsubscribe with no body at all keeps the global delete path', async () => {
    const { status, deleteCalls } = await runEndpoint(UNSUBSCRIBE, undefined);
    assert.equal(status, 200);
    assert.equal(deleteCalls.length, 1);
    const query = queryOf(deleteCalls[0]);
    assert.equal(query.get('user_id'), 'eq.user-1');
    assert.equal(query.get('fcm_token'), null);
});

test('W1: fcm_token null keeps the global delete path', async () => {
    const { status, deleteCalls } = await runEndpoint(UNSUBSCRIBE, { fcm_token: null });
    assert.equal(status, 200);
    assert.equal(deleteCalls.length, 1);
    const query = queryOf(deleteCalls[0]);
    assert.equal(query.get('user_id'), 'eq.user-1');
    assert.equal(query.get('fcm_token'), null);
});

test('W1: an empty fcm_token is rejected', async () => {
    const { status, deleteCalls } = await runEndpoint(UNSUBSCRIBE, { fcm_token: '' });
    assert.equal(status, 400);
    assert.equal(deleteCalls.length, 0);
});

test('W1: a whitespace-only fcm_token is rejected', async () => {
    const { status, deleteCalls } = await runEndpoint(UNSUBSCRIBE, { fcm_token: '   ' });
    assert.equal(status, 400);
    assert.equal(deleteCalls.length, 0);
});

test('W1: a non-string fcm_token is rejected', async () => {
    const { status, deleteCalls } = await runEndpoint(UNSUBSCRIBE, { fcm_token: 42 });
    assert.equal(status, 400);
    assert.equal(deleteCalls.length, 0);
});

test('W1: the token is sliced at 512 characters', async () => {
    const token = 'x'.repeat(600);
    const { status, deleteCalls } = await runEndpoint(UNSUBSCRIBE, { fcm_token: token });
    assert.equal(status, 200);
    assert.equal(deleteCalls.length, 1);
    assert.equal(queryOf(deleteCalls[0]).get('fcm_token'), 'eq.' + 'x'.repeat(512));
});

test('W1: the fcm_token filter is URL-encoded', async () => {
    const { deleteCalls } = await runEndpoint(UNSUBSCRIBE, { fcm_token: 'tok & more' });
    assert.equal(deleteCalls.length, 1);
    assert.ok(deleteCalls[0].includes('fcm_token=eq.tok%20%26%20more'), deleteCalls[0]);
    assert.equal(queryOf(deleteCalls[0]).get('user_id'), 'eq.user-1');
});

test('W2: a silent subscribe sends no admin ping', async () => {
    const { status, calls } = await runEndpoint(SUBSCRIBE, { fcm_token: 'new-token', silent: true }, { subs: [] });
    assert.equal(status, 200);
    assert.equal(telegramCalls(calls).length, 0);
});

test('W2: an explicit subscribe still pings the admin chat once', async () => {
    const { status, calls } = await runEndpoint(SUBSCRIBE, { fcm_token: 'new-token' }, { subs: [] });
    assert.equal(status, 200);
    assert.equal(telegramCalls(calls).length, 1);
});

test('W2: silent:false still pings', async () => {
    const { status, calls } = await runEndpoint(SUBSCRIBE, { fcm_token: 'new-token', silent: false }, { subs: [] });
    assert.equal(status, 200);
    assert.equal(telegramCalls(calls).length, 1);
});

test('W2: a truthy string silent does not silence', async () => {
    const { status, calls } = await runEndpoint(SUBSCRIBE, { fcm_token: 'new-token', silent: 'true' }, { subs: [] });
    assert.equal(status, 200);
    assert.equal(telegramCalls(calls).length, 1);
});

test('W2: a silent call for an already-registered token sends no ping', async () => {
    const { calls } = await runEndpoint(SUBSCRIBE, { fcm_token: 'known-token', silent: true }, { subs: known });
    assert.equal(telegramCalls(calls).length, 0);
});

test('W3: the subscribe upsert stamps updated_at', async () => {
    const before = Date.now();
    const { upsert } = await runEndpoint(SUBSCRIBE, { fcm_token: 'new-token' }, { subs: [] });
    assert.ok(upsert, 'expected the subscribe upsert body');
    assert.equal(upsert.user_id, 'user-1');
    assert.equal(upsert.fcm_token, 'new-token');
    const stamped = Date.parse(upsert.updated_at);
    assert.ok(Number.isFinite(stamped), 'updated_at must be a parseable timestamp');
    assert.ok(stamped >= before - 5000 && stamped <= Date.now() + 5000, `timestamp out of range: ${upsert.updated_at}`);
});
