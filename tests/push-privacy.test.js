'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const { WORK_URL, WORK_TITLE, MARKER, runLane, callWorkTitleForPush } = require('./push-privacy-harness');

const WORKER = path.join(__dirname, '..', 'asb-backend', 'src', 'index.js');

/* Captured from the code before this change. SHA-256 keeps the assertion on
   bytes without copying any title into the test. */
const TITLE_HASH = {
    commentSaved: '95ff6c5fffc439b568184598f7a3a785763060b702576af6f7290bac7f961e0e',
    readerReply: '6b318f2993260c97d4e546f9af9e15ed25f6270446278f497e4a5d4d04e85fec',
    creatorReply: 'c03bf2c42be78bfad42bcb3cb58885b7abd27131bd20e56490beb6be73f85a77',
    officeReply: '4f0a445e91dfc284ba22ae0adbd169bf45abf69db57004122c92675929cc851f'
};

const hash = (value) => crypto.createHash('sha256').update(String(value), 'utf8').digest('hex');
const fields = (call) => ({ user: call[1], title: call[2], body: call[3], link: call[4], kind: call[5] });

const assertPrivatePayload = (call, titleHash) => {
    const payload = fields(call);
    assert.ok(!JSON.stringify(payload).includes(MARKER), 'comment text leaked into a push field');
    assert.equal(payload.body, WORK_TITLE, 'the body must be the work title and nothing else');
    assert.equal(hash(payload.title), titleHash, 'the title must not change');
    assert.ok(payload.link.endsWith(WORK_URL), payload.link);
    assert.equal(payload.kind, 'comments');
};

const parentComment = () => ({
    id: 'p1', url: WORK_URL, name: 'Parent Reader', content: 'parent text',
    user_id: 'user-a', status: 'approved'
});

const pendingComment = (overrides = {}) => ({
    id: 'c1', url: WORK_URL, name: 'Reader', content: MARKER,
    user_id: 'user-b', status: 'pending', ...overrides
});

test('a newly approved comment pushes the work title, never its text', async () => {
    const run = await runLane('comment-approved', {
        comments: [pendingComment()]
    });
    assert.equal(run.status, 200);
    assert.equal(run.pushCalls.length, 1);
    assertPrivatePayload(run.pushCalls[0], TITLE_HASH.commentSaved);
});

test('a reader reply notifies the parent with the work title, never the reply text', async () => {
    const run = await runLane('reader-reply', {
        comments: [
            parentComment(),
            pendingComment({ id: 'c2', user_id: 'user-b', parent_id: 'p1' })
        ]
    });
    assert.equal(run.status, 200);
    assert.equal(run.pushCalls.length, 2);
    const saved = run.pushCalls.find(call => call[1] === 'user-b');
    const toParent = run.pushCalls.find(call => call[1] === 'user-a');
    assert.ok(saved, 'the reply author must be told the comment was saved');
    assert.ok(toParent, 'the parent author must be told a reply arrived');
    assertPrivatePayload(saved, TITLE_HASH.commentSaved);
    assertPrivatePayload(toParent, TITLE_HASH.readerReply);
});

test('a creator reply from the panel carries the work title', async () => {
    const run = await runLane('panel-reply', { comments: [parentComment()] });
    assert.equal(run.status, 200);
    assert.equal(run.pushCalls.length, 1);
    assertPrivatePayload(run.pushCalls[0], TITLE_HASH.creatorReply);
});

test('a creator reply typed in the private chat carries the work title', async () => {
    const run = await runLane('creator-private', { comments: [parentComment()] });
    assert.equal(run.status, 200);
    assert.equal(run.pushCalls.length, 1);
    assertPrivatePayload(run.pushCalls[0], TITLE_HASH.creatorReply);
});

test('an official reply sent from Telegram carries the work title', async () => {
    const run = await runLane('office-reply', { comments: [parentComment()] });
    assert.equal(run.status, 200);
    assert.equal(run.pushCalls.length, 1);
    assertPrivatePayload(run.pushCalls[0], TITLE_HASH.officeReply);
});

test('a failed work lookup sends an empty body and still sends the push', async () => {
    const run = await runLane('comment-approved', {
        comments: [pendingComment()],
        workLookup: 'fail'
    });
    assert.equal(run.status, 200);
    assert.equal(run.pushCalls.length, 1);
    const payload = fields(run.pushCalls[0]);
    assert.equal(payload.body, '');
    assert.ok(!JSON.stringify(payload).includes(MARKER));
    assert.equal(hash(payload.title), TITLE_HASH.commentSaved);
});

test('a failed lookup in the office reply lane still sends the push, with an empty body', async () => {
    const run = await runLane('office-reply', {
        comments: [parentComment()],
        workLookup: 'fail'
    });
    assert.equal(run.status, 200);
    assert.equal(run.pushCalls.length, 1);
    const payload = fields(run.pushCalls[0]);
    assert.equal(payload.body, '');
    assert.ok(!JSON.stringify(payload).includes(MARKER));
    assert.equal(hash(payload.title), TITLE_HASH.officeReply);
});

test('the panel reply still pushes when only the title lookup fails', async () => {
    const run = await runLane('panel-reply', {
        comments: [parentComment()],
        workLookup: 'first-ok-then-fail'
    });
    assert.equal(run.status, 200);
    assert.equal(run.pushCalls.length, 1);
    assert.equal(fields(run.pushCalls[0]).body, '');
});

test('the private-chat reply still pushes when only the title lookup fails', async () => {
    const run = await runLane('creator-private', {
        comments: [parentComment()],
        workLookup: 'first-ok-then-fail'
    });
    assert.equal(run.status, 200);
    assert.equal(run.pushCalls.length, 1);
    assert.equal(fields(run.pushCalls[0]).body, '');
});

test('workTitleForPush returns the bare title for an absolute or trailing-slash URL', async () => {
    const absolute = await callWorkTitleForPush(`https://www.asbpub.ir${WORK_URL}`);
    assert.equal(absolute.missing, false);
    assert.equal(absolute.value, WORK_TITLE);
    const trailing = await callWorkTitleForPush(`${WORK_URL}/`);
    assert.equal(trailing.value, WORK_TITLE);
});

test('workTitleForPush finds a raw non-ASCII work URL from an encoded page URL', async () => {
    const raw = '/main/short-story/quim-monz\u00f3/dos-ramos-de-rosas';
    const encoded = 'https://www.asbpub.ir/main/short-story/quim-monz%C3%B3/dos-ramos-de-rosas';
    const result = await callWorkTitleForPush(encoded, {
        workRows: [{ url: raw, slug: 'dos-ramos-de-rosas', title: WORK_TITLE }]
    });
    assert.equal(result.value, WORK_TITLE);
});

test('workTitleForPush fails soft to an empty string', async () => {
    const failed = await callWorkTitleForPush(`https://www.asbpub.ir${WORK_URL}`, { workLookup: 'fail' });
    assert.equal(failed.value, '');
    const missing = await callWorkTitleForPush('/', { workRows: [] });
    assert.equal(missing.value, '');
    const noTitle = await callWorkTitleForPush(WORK_URL, {
        workRows: [{ url: WORK_URL, slug: 'push-privacy-sample', title: null }]
    });
    assert.equal(noTitle.value, '');
    const empty = await callWorkTitleForPush('');
    assert.equal(empty.value, '');
});

test('every sendWebPushToUser call builds its body from the work title', () => {
    const src = fs.readFileSync(WORKER, 'utf8');
    assert.match(src, /async function workTitleForPush\s*\(/);
    const calls = findCalls(src, 'sendWebPushToUser');
    assert.equal(calls.length, 6, 'expected all six live push call sites');
    for (const call of calls) {
        const args = splitTopLevel(call.args);
        assert.equal(args.length, 6, `unexpected argument count in ${call.snippet}`);
        const body = args[3].trim();
        assert.match(body, /^await\s+workTitleForPush\s*\(/, `body must come from workTitleForPush: ${call.snippet}`);
        assert.ok(!/pushPreview|\.content\b|newOfficialReply/.test(call.text),
            `comment text must not reach a push call: ${call.snippet}`);
    }
});

const findCalls = (src, name) => {
    const calls = [];
    let index = 0;
    while ((index = src.indexOf(name, index)) !== -1) {
        const before = src.slice(Math.max(0, index - 30), index);
        const open = src.indexOf('(', index + name.length);
        if (open === -1) break;
        const between = src.slice(index + name.length, open);
        if (/function\s+$/.test(before) || between.trim() !== '') {
            index = open + 1;
            continue;
        }
        let depth = 0;
        let quote = null;
        let end = -1;
        for (let i = open; i < src.length; i += 1) {
            const ch = src[i];
            if (quote) {
                if (ch === '\\') { i += 1; continue; }
                if (ch === quote) quote = null;
                continue;
            }
            if (ch === '"' || ch === "'" || ch === '`') { quote = ch; continue; }
            if (ch === '(') depth += 1;
            if (ch === ')') {
                depth -= 1;
                if (depth === 0) { end = i; break; }
            }
        }
        if (end === -1) break;
        const args = src.slice(open + 1, end);
        calls.push({
            args,
            text: src.slice(index, end + 1),
            snippet: `${src.slice(index, open + 1)}…${src.slice(end, end + 1)}`
        });
        index = end + 1;
    }
    return calls;
};

const splitTopLevel = (text) => {
    const parts = [];
    let depth = 0;
    let quote = null;
    let start = 0;
    for (let i = 0; i < text.length; i += 1) {
        const ch = text[i];
        if (quote) {
            if (ch === '\\') { i += 1; continue; }
            if (ch === quote) quote = null;
            continue;
        }
        if (ch === '"' || ch === "'" || ch === '`') { quote = ch; continue; }
        if (ch === '(' || ch === '[' || ch === '{') depth += 1;
        else if (ch === ')' || ch === ']' || ch === '}') depth -= 1;
        else if (ch === ',' && depth === 0) {
            parts.push(text.slice(start, i));
            start = i + 1;
        }
    }
    parts.push(text.slice(start));
    return parts;
};
