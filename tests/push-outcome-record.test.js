'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { runSend } = require('./push-worker-harness');

const SUB = (uid, token) => ({ user_id: uid, fcm_token: token });

const fcmError = ({ code = 400, message = 'ignored', status = '', errorCode = '' } = {}) => ({
    status: code,
    body: {
        error: {
            code,
            message,
            ...(status ? { status } : {}),
            ...(errorCode ? { details: [{ '@type': 'type.googleapis.com/google.firebase.fcm.v1.FcmError', errorCode }] } : {})
        }
    }
});

const UNREGISTERED = fcmError({ code: 404, message: 'Requested entity was not found.', status: 'NOT_FOUND', errorCode: 'UNREGISTERED' });

const outcomeLines = (logs) => logs
    .filter(l => l.includes('"push_send"'))
    .map(l => JSON.parse(l));

const fcmCalls = (calls) => calls.filter(c => new URL(c.url).hostname === 'fcm.googleapis.com');

test('W8: a blocked user produces one skipped/blocked line and no send', async () => {
    const { logs, calls, deleteCalls } = await runSend({ prefs: [{ user_id: 'user-1' }] });
    const lines = outcomeLines(logs);
    assert.equal(lines.length, 1);
    assert.deepEqual(lines[0], { event: 'push_send', outcome: 'skipped', reason: 'blocked', u: 'user-1' });
    assert.equal(fcmCalls(calls).length, 0);
    assert.equal(deleteCalls.length, 0);
});

test('W8: no subscription rows produce one skipped/no_rows line', async () => {
    const { logs, calls } = await runSend({ subs: [] });
    const lines = outcomeLines(logs);
    assert.equal(lines.length, 1);
    assert.equal(lines[0].outcome, 'skipped');
    assert.equal(lines[0].reason, 'no_rows');
    assert.equal(fcmCalls(calls).length, 0);
});

test('W8: no user id produces one skipped/no_user line and no fetch', async () => {
    const { logs, calls } = await runSend({ userId: '', subs: [] });
    const lines = outcomeLines(logs);
    assert.equal(lines.length, 1);
    assert.equal(lines[0].outcome, 'skipped');
    assert.equal(lines[0].reason, 'no_user');
    assert.equal(calls.length, 0);
});

test('W8: a sent device produces one line with the FCM status', async () => {
    const { logs } = await runSend({
        userId: 'user-1234567890',
        subs: [SUB('user-1234567890', 'token-a')],
        fcm: () => ({ status: 200, body: { name: 'ok' } })
    });
    const lines = outcomeLines(logs);
    assert.equal(lines.length, 1);
    assert.equal(lines[0].outcome, 'sent');
    assert.equal(lines[0].fcm_status, 200);
    assert.equal(lines[0].u, 'user-123');
});

test('W8: two devices produce one line each', async () => {
    const { logs } = await runSend({
        userId: 'user-1234567890',
        subs: [SUB('user-1234567890', 'token-a'), SUB('user-1234567890', 'token-b')],
        fcm: () => ({ status: 200, body: { name: 'ok' } })
    });
    const lines = outcomeLines(logs);
    assert.equal(lines.length, 2);
    assert.ok(lines.every(l => l.outcome === 'sent'));
    assert.ok(lines.every(l => l.u === 'user-123'));
});

test('W8: a structured failure records the error code', async () => {
    const { logs } = await runSend({ subs: [SUB('user-1', 'token-a')], fcm: () => UNREGISTERED });
    const lines = outcomeLines(logs);
    assert.equal(lines.length, 1);
    assert.equal(lines[0].outcome, 'failed');
    assert.equal(lines[0].fcm_status, 404);
    assert.equal(lines[0].error_code, 'UNREGISTERED');
});

test('W8: an unstructured failure records no error code', async () => {
    const { logs } = await runSend({
        subs: [SUB('user-1', 'token-a')],
        fcm: () => ({ status: 404, body: '' })
    });
    const lines = outcomeLines(logs);
    assert.equal(lines.length, 1);
    assert.equal(lines[0].outcome, 'failed');
    assert.equal(lines[0].fcm_status, 404);
    assert.equal(lines[0].error_code, null);
});

test('W8: a network failure records no status and no error code', async () => {
    const { logs } = await runSend({
        subs: [SUB('user-1', 'token-a')],
        fcm: () => { throw new Error('MARKER-NETWORK-ERROR'); }
    });
    const lines = outcomeLines(logs);
    assert.equal(lines.length, 1);
    assert.equal(lines[0].outcome, 'failed');
    assert.equal(lines[0].fcm_status, null);
    assert.equal(lines[0].error_code, null);
    assert.ok(!logs.join('\n').includes('MARKER-NETWORK-ERROR'));
});

test('W8: the line carries only the allowed fields and no payload text', async () => {
    const title = 'MARKER-TITLE-77f3';
    const body = 'MARKER-BODY-77f3';
    const link = 'https://www.asbpub.ir/main/MARKER-LINK-77f3';
    const token = 'MARKER-TOKEN-77f3';
    const { logs, puts } = await runSend({
        userId: 'user-1234567890',
        subs: [SUB('user-1234567890', token)],
        title,
        body,
        link,
        fcm: () => UNREGISTERED
    });
    const lines = outcomeLines(logs);
    assert.equal(lines.length, 1);
    const allowed = new Set(['event', 'outcome', 'reason', 'u', 'fcm_status', 'error_code']);
    for (const key of Object.keys(lines[0])) assert.ok(allowed.has(key), key);
    const joined = logs.join('\n');
    for (const marker of [title, body, link, token, 'MARKER-LINK-77f3']) {
        assert.ok(!joined.includes(marker), marker);
    }
    assert.equal(puts.length, 0, 'the outcome record must not persist anything');
});
