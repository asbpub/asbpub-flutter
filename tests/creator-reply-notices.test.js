'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const crypto = require('node:crypto');
const {
    WORK_URL, WORK_TITLE, runApproval, callNotify, callReplyParentContext, callCreatorUserIds
} = require('./creator-notice-harness');

const hash = (value) => crypto.createHash('sha256').update(String(value), 'utf8').digest('hex');

/* The exact reader reply-push title already used in stage 2 (index.js ~8151),
   captured as a hash so the assertion stays on bytes. The creator push must
   reuse this same string, not a new one. */
const READER_REPLY_TITLE_HASH = '6b318f2993260c97d4e546f9af9e15ed25f6270446278f497e4a5d4d04e85fec';
const READER_REPLY_TITLE = 'کاربری به دیدگاه شما پاسخ داده‌است.';

const fields = (call) => ({ user: call[1], title: call[2], body: call[3], link: call[4], kind: call[5] });

const officialParent = (overrides = {}) => ({
    id: 'p1', url: WORK_URL, name: 'مترجم اثر', content: 'official answer text',
    user_id: null, official_role: 'translator', status: 'approved', ...overrides
});
const readerReply = (overrides = {}) => ({
    id: 'c2', url: WORK_URL, name: 'Reader', content: 'the reader reply text',
    user_id: 'user-b', parent_id: 'p1', status: 'pending', official_role: null, ...overrides
});

/* ---------------------------------------------------------------------------
   Item 1 — the «in reply to» line a creator notice carries
   --------------------------------------------------------------------------- */

test('replyParentContext names a reader parent and quotes its first sixty characters', () => {
    const res = callReplyParentContext({ name: 'Parent Reader', content: 'parent text' });
    assert.equal(res.missing, false, 'replyParentContext must exist');
    assert.ok(res.value.includes('در پاسخ به Parent Reader:'), res.value);
    assert.ok(res.value.includes('<i>parent text...</i>'), res.value);
});

test('replyParentContext uses the official role label, not a personal name', () => {
    const res = callReplyParentContext({ name: 'Some Person', content: 'x', official_role: 'translator' });
    assert.equal(res.missing, false);
    assert.ok(res.value.includes('در پاسخ به مترجم اثر:'), res.value);
    assert.ok(!res.value.includes('Some Person'), res.value);
});

test('replyParentContext is empty for a top-level comment (no parent)', () => {
    const res = callReplyParentContext(null);
    assert.equal(res.missing, false);
    assert.equal(res.value, '');
});

test('replyParentContext truncates the parent text to sixty characters', () => {
    const res = callReplyParentContext({ name: 'N', content: 'a'.repeat(80) });
    assert.equal(res.missing, false);
    assert.ok(res.value.includes('<i>' + 'a'.repeat(60) + '...</i>'), res.value);
    assert.ok(!res.value.includes('a'.repeat(61)), 'must not quote beyond sixty characters');
});

test('a creator notice for a reply names the parent comment', async () => {
    const run = await callNotify(readerReply(), {
        comments: [{ id: 'p1', url: WORK_URL, name: 'Parent Reader', content: 'parent text', user_id: 'user-a', status: 'approved' }]
    });
    assert.equal(run.telegramSends.length, 1);
    const text = run.telegramSends[0].text;
    assert.ok(text.includes('در پاسخ به Parent Reader:'), text);
    assert.ok(text.includes('<i>parent text...</i>'), text);
});

test('a creator notice for a reply to an official answer uses the role label', async () => {
    const run = await callNotify(readerReply(), { comments: [officialParent()] });
    assert.equal(run.telegramSends.length, 1);
    const text = run.telegramSends[0].text;
    assert.ok(text.includes('در پاسخ به مترجم اثر:'), text);
    assert.ok(text.includes('<i>official answer text...</i>'), text);
});

test('a top-level creator notice stays exactly as today', async () => {
    const comment = { id: 'c1', url: WORK_URL, name: 'Reader', content: 'top text', parent_id: null, official_role: null };
    const run = await callNotify(comment, { comments: [] });
    assert.equal(run.telegramSends.length, 1);
    const expected =
        `💬 <b>دیدگاه جدیدی برای اثر «${WORK_TITLE}» ثبت شد:</b>\n\n` +
        `👤 <b>Reader</b>:\n` +
        `«top text»\n\n` +
        `↩︎ می‌توانید با ریپلای روی همین پیام، پاسخ خود را برای خواننده بنویسید یا از طریق پنل، بخش دیدگاه‌ها، اقدام کنید.\n` +
        `کد: <code>comment:${WORK_URL}:c1</code>`;
    assert.equal(run.telegramSends[0].text, expected);
    assert.ok(!run.telegramSends[0].text.includes('در پاسخ به'), 'no parent line on a top-level comment');
});

/* ---------------------------------------------------------------------------
   Item 2 — resolve the creator site account behind an official reply
   --------------------------------------------------------------------------- */

test('creatorUserIdsForRole resolves the translator name to its site account', async () => {
    const res = await callCreatorUserIds(
        { translator: 'Sample Translator', author: 'Sample Author' },
        'translator',
        [{ creator_name: 'Sample Translator', user_id: 'u1' }]
    );
    assert.equal(res.missing, false, 'creatorUserIdsForRole must exist');
    assert.deepEqual(res.value, ['u1']);
});

test('creatorUserIdsForRole resolves the author name to its site account', async () => {
    const res = await callCreatorUserIds(
        { translator: 'Sample Translator', author: 'Sample Author' },
        'author',
        [{ creator_name: 'Sample Author', user_id: 'u2' }]
    );
    assert.equal(res.missing, false);
    assert.deepEqual(res.value, ['u2']);
});

test('creatorUserIdsForRole returns empty when no account is linked', async () => {
    const res = await callCreatorUserIds({ translator: 'Sample Translator' }, 'translator', []);
    assert.equal(res.missing, false);
    assert.deepEqual(res.value, []);
});

test('creatorUserIdsForRole resolves every name listed for the role', async () => {
    const res = await callCreatorUserIds(
        { translator: 'First Name، Second Name' },
        'translator',
        [{ creator_name: 'First Name', user_id: 'u1' }, { creator_name: 'Second Name', user_id: 'u2' }]
    );
    assert.equal(res.missing, false);
    assert.deepEqual(res.value, ['u1', 'u2']);
});

test('creatorUserIdsForRole returns empty for a missing work or role', async () => {
    assert.deepEqual((await callCreatorUserIds(null, 'translator', [])).value, []);
    assert.deepEqual((await callCreatorUserIds({ translator: 'X' }, null, [])).value, []);
});

/* ---------------------------------------------------------------------------
   Item 2 — the stage-2 web push when a reader replies to an official answer
   --------------------------------------------------------------------------- */

test('a reader reply to an official answer pushes the linked creator account', async () => {
    const run = await runApproval([officialParent(), readerReply()], {
        creatorAccounts: [{ creator_name: 'Sample Translator', user_id: 'creator-site-1' }]
    });
    assert.equal(run.status, 200);
    const toCreator = run.pushCalls.find(call => call[1] === 'creator-site-1');
    assert.ok(toCreator, 'the creator must receive a reply push');
    const payload = fields(toCreator);
    assert.equal(hash(payload.title), READER_REPLY_TITLE_HASH, 'must reuse the reader reply title');
    assert.equal(payload.title, READER_REPLY_TITLE);
    assert.equal(payload.body, WORK_TITLE);
    assert.ok(payload.link.endsWith(WORK_URL), payload.link);
    assert.equal(payload.kind, 'comments');
});

test('a reader reply to an official answer with no linked account stays silent', async () => {
    const run = await runApproval([officialParent(), readerReply()], { creatorAccounts: [] });
    assert.equal(run.status, 200);
    assert.equal(run.pushCalls.length, 1, 'only the reply author hears "saved"');
    assert.equal(run.pushCalls[0][1], 'user-b');
});

test('the creator push never goes to the reader who wrote the reply', async () => {
    const run = await runApproval([officialParent(), readerReply()], {
        creatorAccounts: [{ creator_name: 'Sample Translator', user_id: 'user-b' }]
    });
    assert.equal(run.status, 200);
    const toReplyAuthor = run.pushCalls.filter(call => call[1] === 'user-b');
    assert.equal(toReplyAuthor.length, 1, 'only the saved push, never a second reply push to self');
});

test('a reader reply to a reader comment still pushes the parent reader (unchanged)', async () => {
    const run = await runApproval([
        { id: 'p1', url: WORK_URL, name: 'Parent Reader', content: 'parent text', user_id: 'user-a', status: 'approved', official_role: null },
        readerReply()
    ], { creatorAccounts: [] });
    assert.equal(run.status, 200);
    assert.equal(run.pushCalls.length, 2);
    const toParent = run.pushCalls.find(call => call[1] === 'user-a');
    assert.ok(toParent, 'the parent reader must still be notified');
    assert.equal(hash(fields(toParent).title), READER_REPLY_TITLE_HASH);
});