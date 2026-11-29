'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { runSend, runDo, queryOf } = require('./push-worker-harness');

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
const SENDER_MISMATCH = fcmError({ code: 403, message: 'SenderId mismatch', status: 'PERMISSION_DENIED', errorCode: 'SENDER_ID_MISMATCH' });
const INVALID_ARGUMENT = fcmError({ code: 400, message: 'The registration token is not a valid FCM registration token', status: 'INVALID_ARGUMENT' });
const QUOTA = fcmError({ code: 429, message: 'Quota exceeded', status: 'RESOURCE_EXHAUSTED', errorCode: 'QUOTA_EXCEEDED' });

const SUBS = [{ user_id: 'user-1', fcm_token: 'token-a' }];

const telegramTexts = (calls) => calls
    .filter(c => new URL(c.url).hostname === 'api.telegram.org')
    .map(c => { try { return JSON.parse(c.body).text || ''; } catch (e) { return ''; } });

const lastTelegramText = (calls) => telegramTexts(calls).slice(-1)[0] || '';

const pruneHeldLine = (count) => `⚠️ ${count} توکن خطای اعتبار داد، اما چون منشأ خطا احتمالاً پیام یا تنظیمات بود و نه دستگاه کاربر، حذف نشد.`;
const purgeLeftLine = (count) => `⚠️ تلاش برای حذف ${count} توکن مُرده سه بار به خطا خورد و این توکن‌ها هنوز در فهرست مانده‌اند.`;

const manyEntries = (count) => Array.from({ length: count }, (_, i) => ({
    token: 'token-' + i,
    name: 'Reader ' + i
}));

const answerByToken = (answers) => (token) => answers[token] || { status: 200, body: { name: 'ok' } };

const outcomeLines = (logs) => logs
    .filter(l => l.includes('"push_send"'))
    .map(l => JSON.parse(l));

/* ---- single-user lane ---- */

test('W4: an UNREGISTERED device is deleted for that caller only', async () => {
    const { deleteCalls } = await runSend({ subs: SUBS, fcm: () => UNREGISTERED });
    assert.equal(deleteCalls.length, 1, 'expected one DELETE for the dead token');
    const query = queryOf(deleteCalls[0]);
    assert.equal(query.get('user_id'), 'eq.user-1');
    assert.equal(query.get('fcm_token'), 'eq.token-a');
});

test('W4: SENDER_ID_MISMATCH is recorded but not pruned', async () => {
    const { deleteCalls, logs } = await runSend({ subs: SUBS, fcm: () => SENDER_MISMATCH });
    assert.equal(deleteCalls.length, 0);
    const line = outcomeLines(logs)[0];
    assert.equal(line.outcome, 'failed');
    assert.equal(line.error_code, 'SENDER_ID_MISMATCH');
});

test('W4: INVALID_ARGUMENT is recorded but not pruned', async () => {
    const { deleteCalls, logs } = await runSend({ subs: SUBS, fcm: () => INVALID_ARGUMENT });
    assert.equal(deleteCalls.length, 0);
    assert.equal(outcomeLines(logs)[0].error_code, 'INVALID_ARGUMENT');
});

test('W4: a bare 404 does not prune', async () => {
    const { deleteCalls } = await runSend({ subs: SUBS, fcm: () => ({ status: 404, body: '' }) });
    assert.equal(deleteCalls.length, 0);
});

test('W4: an English not-found message alone does not prune', async () => {
    const { deleteCalls } = await runSend({
        subs: SUBS,
        fcm: () => ({ status: 404, body: { error: { message: 'Requested entity was not found.' } } })
    });
    assert.equal(deleteCalls.length, 0);
});

test('W4: a retryable structured error does not prune', async () => {
    const { deleteCalls } = await runSend({ subs: SUBS, fcm: () => QUOTA });
    assert.equal(deleteCalls.length, 0);
});

test('W4: an invalid payload blocks UNREGISTERED pruning', async () => {
    const longToken = 'x'.repeat(513);
    const { deleteCalls } = await runSend({
        subs: [{ user_id: 'user-1', fcm_token: longToken }],
        fcm: () => UNREGISTERED
    });
    assert.equal(deleteCalls.length, 0);
});

test('W4: a healthy send deletes nothing', async () => {
    const { deleteCalls } = await runSend({ subs: SUBS, fcm: () => ({ status: 200, body: { name: 'ok' } }) });
    assert.equal(deleteCalls.length, 0);
});

/* ---- broadcast Durable Object ---- */

test('P1: a dead token from the final chunk is still deleted', async () => {
    const result = await runDo({
        entries: [{ token: 'final-dead', name: 'Reader' }],
        fcm: answerByToken({ 'final-dead': UNREGISTERED })
    });
    assert.equal(result.hasJob, false, 'the job should finish');
    assert.equal(result.deleteCalls.length, 1, 'the final chunk must still purge');
    assert.equal(queryOf(result.deleteCalls[0]).get('fcm_token'), 'eq.final-dead');
    assert.ok(lastTelegramText(result.calls).includes('یک توکن مرده'), lastTelegramText(result.calls));
});

test('P6: a non-final bare 404 does not prune', async () => {
    const result = await runDo({
        entries: manyEntries(31),
        fcm: answerByToken({ 'token-0': { status: 404, body: '' } })
    });
    assert.equal(result.hasJob, false);
    assert.equal(result.deleteCalls.length, 0);
});

test('P6: a non-final English not-found message alone does not prune', async () => {
    const result = await runDo({
        entries: manyEntries(31),
        fcm: answerByToken({ 'token-0': { status: 404, body: { error: { message: 'Requested entity was not found.' } } } })
    });
    assert.equal(result.hasJob, false);
    assert.equal(result.deleteCalls.length, 0);
});

test('P6: a non-final structured UNREGISTERED still prunes', async () => {
    const result = await runDo({
        entries: manyEntries(31),
        fcm: answerByToken({ 'token-0': UNREGISTERED })
    });
    assert.equal(result.hasJob, false);
    assert.equal(result.deleteCalls.length, 1);
    assert.equal(queryOf(result.deleteCalls[0]).get('fcm_token'), 'eq.token-0');
});

test('P6: SENDER_ID_MISMATCH prunes', async () => {
    const result = await runDo({
        entries: manyEntries(31),
        fcm: answerByToken({ 'token-0': SENDER_MISMATCH })
    });
    assert.equal(result.deleteCalls.length, 1);
    assert.equal(queryOf(result.deleteCalls[0]).get('fcm_token'), 'eq.token-0');
});

test('P6: INVALID_ARGUMENT prunes', async () => {
    const result = await runDo({
        entries: manyEntries(31),
        fcm: answerByToken({ 'token-0': INVALID_ARGUMENT })
    });
    assert.equal(result.deleteCalls.length, 1);
    assert.equal(queryOf(result.deleteCalls[0]).get('fcm_token'), 'eq.token-0');
});

test('P6: INVALID_ARGUMENT without a successful send never prunes', async () => {
    const result = await runDo({
        entries: [{ token: 'token-0', name: 'Reader 0' }, { token: 'token-1', name: 'Reader 1' }],
        fcm: answerByToken({ 'token-0': INVALID_ARGUMENT, 'token-1': QUOTA })
    });
    assert.equal(result.hasJob, false);
    assert.equal(result.deleteCalls.length, 0);
});

test('P6: INVALID_ARGUMENT with a valid payload does not prune a long token', async () => {
    const longToken = 'x'.repeat(513);
    const result = await runDo({
        entries: [{ token: longToken, name: 'Reader 0' }, { token: 'token-1', name: 'Reader 1' }, { token: 'token-2', name: 'Reader 2' }],
        fcm: answerByToken({ [longToken]: INVALID_ARGUMENT, 'token-1': QUOTA })
    });
    assert.equal(result.deleteCalls.length, 0);
});

test('P6: INVALID_ARGUMENT does not prune a long title', async () => {
    const result = await runDo({
        title: 'x'.repeat(1025),
        entries: [{ token: 'token-0', name: 'Reader 0' }, { token: 'token-1', name: 'Reader 1' }, { token: 'token-2', name: 'Reader 2' }],
        fcm: answerByToken({ 'token-0': INVALID_ARGUMENT, 'token-1': QUOTA })
    });
    assert.equal(result.deleteCalls.length, 0);
});

test('P6: INVALID_ARGUMENT does not prune a long body', async () => {
    const result = await runDo({
        body: 'x'.repeat(2049),
        entries: [{ token: 'token-0', name: 'Reader 0' }, { token: 'token-1', name: 'Reader 1' }, { token: 'token-2', name: 'Reader 2' }],
        fcm: answerByToken({ 'token-0': INVALID_ARGUMENT, 'token-1': QUOTA })
    });
    assert.equal(result.deleteCalls.length, 0);
});

test('P6: INVALID_ARGUMENT does not prune an off-domain link', async () => {
    const result = await runDo({
        link: 'https://evil.example/main/test',
        entries: [{ token: 'token-0', name: 'Reader 0' }, { token: 'token-1', name: 'Reader 1' }, { token: 'token-2', name: 'Reader 2' }],
        fcm: answerByToken({ 'token-0': INVALID_ARGUMENT, 'token-1': QUOTA })
    });
    assert.equal(result.deleteCalls.length, 0);
});

test('P6: INVALID_ARGUMENT does not prune a non-https link', async () => {
    const result = await runDo({
        link: 'http://www.asbpub.ir/main/test',
        entries: [{ token: 'token-0', name: 'Reader 0' }, { token: 'token-1', name: 'Reader 1' }, { token: 'token-2', name: 'Reader 2' }],
        fcm: answerByToken({ 'token-0': INVALID_ARGUMENT, 'token-1': QUOTA })
    });
    assert.equal(result.deleteCalls.length, 0);
});

test('P6: every token INVALID_ARGUMENT deletes nothing and reports one held line', async () => {
    const result = await runDo({
        entries: manyEntries(31),
        fcm: () => INVALID_ARGUMENT
    });
    assert.equal(result.hasJob, false);
    assert.equal(result.deleteCalls.length, 0);
    const report = lastTelegramText(result.calls);
    assert.equal((report.match(/توکن خطای اعتبار داد/g) || []).length, 1, report);
    assert.ok(report.includes(pruneHeldLine('۳۱')), report);
});

test('P6: one bad token among many successes is pruned', async () => {
    const result = await runDo({
        entries: manyEntries(6),
        fcm: answerByToken({ 'token-0': INVALID_ARGUMENT })
    });
    assert.equal(result.deleteCalls.length, 1);
    assert.equal(queryOf(result.deleteCalls[0]).get('fcm_token'), 'eq.token-0');
    assert.ok(!lastTelegramText(result.calls).includes('خطای اعتبار داد'), lastTelegramText(result.calls));
});

test('P6: a majority of INVALID_ARGUMENT with some successes prunes nothing', async () => {
    const result = await runDo({
        entries: manyEntries(3),
        fcm: answerByToken({ 'token-0': INVALID_ARGUMENT, 'token-1': INVALID_ARGUMENT })
    });
    assert.equal(result.hasJob, false);
    assert.equal(result.deleteCalls.length, 0);
    assert.ok(lastTelegramText(result.calls).includes(pruneHeldLine('دو')), lastTelegramText(result.calls));
});

test('P6: the exact one-half boundary prunes', async () => {
    const result = await runDo({
        entries: manyEntries(4),
        fcm: answerByToken({ 'token-0': INVALID_ARGUMENT, 'token-1': INVALID_ARGUMENT })
    });
    assert.equal(result.deleteCalls.length, 2);
    const tokens = result.deleteCalls.map(c => queryOf(c).get('fcm_token')).sort();
    assert.deepEqual(tokens, ['eq.token-0', 'eq.token-1']);
    const report = lastTelegramText(result.calls);
    assert.ok(report.includes('دو توکن مرده'), report);
    assert.ok(!report.includes('خطای اعتبار داد'), report);
});

test('P6: the broadcast lane writes no per-device outcome lines', async () => {
    const result = await runDo({
        entries: manyEntries(2),
        fcm: answerByToken({ 'token-0': UNREGISTERED })
    });
    assert.equal(result.logs.filter(l => l.includes('"push_send"')).length, 0);
});

test('P5: a failed DELETE is not counted and is retried', async () => {
    let attempts = 0;
    const result = await runDo({
        entries: [{ token: 'retry-dead', name: 'Reader' }],
        fcm: answerByToken({ 'retry-dead': UNREGISTERED }),
        deleteResponder: () => {
            attempts += 1;
            return attempts === 1 ? { status: 500 } : { status: 204 };
        }
    });
    assert.equal(attempts, 2, 'the token must be retried after a failed DELETE');
    assert.equal(result.hasJob, false);
    assert.ok(lastTelegramText(result.calls).includes('یک توکن مرده'), lastTelegramText(result.calls));
});

test('P5: a DELETE that fails three times is dropped without counting and reported', async () => {
    let attempts = 0;
    const result = await runDo({
        entries: [{ token: 'always-fails', name: 'Reader' }],
        fcm: answerByToken({ 'always-fails': UNREGISTERED }),
        deleteResponder: () => {
            attempts += 1;
            return { status: 500 };
        }
    });
    assert.equal(attempts, 3, 'the purge must stop after three passes');
    assert.equal(result.hasJob, false);
    const report = lastTelegramText(result.calls);
    assert.ok(report.includes(purgeLeftLine('یک')), report);
    assert.ok(!report.includes('توکن مرده'), report);
});

test('P5: a DELETE that succeeds on the third pass is counted once', async () => {
    let attempts = 0;
    const result = await runDo({
        entries: [{ token: 'third-time', name: 'Reader' }],
        fcm: answerByToken({ 'third-time': UNREGISTERED }),
        deleteResponder: () => {
            attempts += 1;
            return attempts < 3 ? { status: 500 } : { status: 204 };
        }
    });
    assert.equal(attempts, 3);
    assert.equal(result.hasJob, false);
    const report = lastTelegramText(result.calls);
    assert.ok(report.includes('یک توکن مرده'), report);
    assert.ok(!report.includes('سه بار به خطا خورد'), report);
});

test('P5: a successful DELETE is counted once', async () => {
    const result = await runDo({
        entries: [{ token: 'gone', name: 'Reader' }],
        fcm: answerByToken({ gone: UNREGISTERED })
    });
    assert.equal(result.deleteCalls.length, 1);
    assert.ok(lastTelegramText(result.calls).includes('یک توکن مرده'), lastTelegramText(result.calls));
});
