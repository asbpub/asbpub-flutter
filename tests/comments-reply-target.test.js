'use strict';

/* Reply-to-a-message in the conversation sheet, the quoted parent above a
   reply's header, and the editable display name. Behavioral tests run the
   real module in the comments-sheet harness; the last group reads the
   sources as text, the way the other contract suites do. */

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

const { makeWorld, load, fire, SESSION, FIXTURE } = require('./comments-sheet-harness');

const ROOT = path.join(__dirname, '..');
const read = (rel) => fs.readFileSync(path.join(ROOT, rel), 'utf8');

const JS = 'js/src/09-interactive-comments-system.js';
const CSS = 'css/src/12-comments.css';
const WORK = 'templates/template.html';

const loaded = async (options = {}) => {
    const world = makeWorld(options);
    load(world);
    await world.flush();
    return world;
};

const openCard = async (world, id) => {
    const card = world.card(id);
    assert.ok(card, `preview card ${id} exists`);
    card.click();
    await world.flush();
};

const msg = (world, id) => world.messages().find((m) => m.dataset.commentId === id);
const targetOf = (world) => world.sheet().querySelector('.comments-sheet-target');
const asOf = (world) => world.sheet().querySelector('.comments-sheet-as');

const ruleBody = (css, selector) => {
    const at = css.indexOf(`${selector} {`);
    assert.notEqual(at, -1, `${selector} is styled`);
    return css.slice(at + selector.length + 1, css.indexOf('}', at));
};

const sectionOf = (html) => {
    const a = html.indexOf('<!-- --- START: Comments Section --- -->');
    const b = html.indexOf('<!-- --- END: Comments Section --- -->');
    assert.notEqual(a, -1);
    assert.notEqual(b, -1);
    return html.slice(a, b);
};

test('R1: the reply arrow is mirrored in the icon itself and every use follows', async () => {
    const js = read(JS);
    assert.ok(js.includes("points: '9 10 4 15 9 20'"), 'the mirrored polyline');
    assert.ok(js.includes("d: 'M20 4v7a4 4 0 0 1-4 4H4'"), 'the mirrored path');
    assert.equal(js.includes('15 10 20 15 15 20'), false, 'the old points are gone');

    const world = await loaded({ comments: FIXTURE });
    await openCard(world, 'r1');
    const divider = world.sheetMessages().querySelector('.sheet-replies-label');
    assert.equal(divider.querySelector('svg').querySelector('polyline').getAttribute('points'), '9 10 4 15 9 20');
    const previewReply = world.card('r3').querySelector('.reply-btn');
    assert.equal(previewReply.querySelector('svg').querySelector('polyline').getAttribute('points'), '9 10 4 15 9 20');

    const css = read(CSS);
    assert.equal(/\.reply-btn[^}]*transform/.test(css), false, 'no CSS mirror on the reply action');
    assert.equal(/\.sheet-replies-label[^}]*transform/.test(css), false, 'no CSS mirror on the divider');
});

test('R2: every live sheet message offers پاسخ beside its heart; pending ones do not', async () => {
    const world = await loaded({ comments: FIXTURE, session: SESSION });
    await openCard(world, 'r1');
    const msgs = world.messages();
    assert.deepEqual(msgs.map((m) => m.dataset.commentId), ['r1', 'a1', 'a3', 'a2']);
    msgs.forEach((m) => {
        const btn = m.querySelector('.sheet-reply-btn');
        assert.ok(btn, `${m.dataset.commentId} offers the reply action`);
        assert.ok(btn.classList.contains('reply-btn'), 'it wears the existing پاسخ look');
        assert.equal(btn.textContent, 'پاسخ');
        assert.ok(btn.querySelector('svg'), 'the mirrored arrow rides along');
        const actions = m.querySelector('.sheet-message-actions');
        assert.ok(actions.querySelector('.comment-like-btn'), 'the heart stays');
    });
    assert.equal(msg(world, 'r1').querySelector('.sheet-reply-btn').getAttribute('aria-label'), 'پاسخ به خواننده‌ی یک');
    assert.equal(msg(world, 'a1').querySelector('.sheet-reply-btn').getAttribute('aria-label'), 'پاسخ به مترجم اثر');
    assert.equal(msg(world, 'a2').querySelector('.sheet-reply-btn').getAttribute('aria-label'), 'پاسخ به خواننده‌ی یک');

    world.sheetInput().value = 'پاسخ آزمایشی';
    world.sheetSend().click();
    await world.flush();
    const pending = msg(world, 'pending-1');
    assert.ok(pending, 'the pending reply joined the conversation');
    assert.equal(pending.querySelector('.sheet-reply-btn'), null, 'nothing to answer on a pending row');
    assert.ok(pending.querySelector('.comment-like-btn'), 'likes stay on the pending row');
});

test('R3: the composer answers the root by default — name only, no excerpt, no X', async () => {
    const world = await loaded({ comments: FIXTURE });
    await openCard(world, 'r1');
    const target = targetOf(world);
    assert.ok(target, 'the target row sits above the composer');
    assert.equal(target.querySelector('.sheet-quote-name').textContent, 'به خواننده‌ی یک');
    const excerpt = target.querySelector('.sheet-quote-text');
    assert.ok(excerpt.hidden || excerpt.textContent === '', 'no excerpt on the default');
    assert.ok(target.querySelector('.comments-sheet-target-cancel').hidden, 'no X on the default');
});

test('R4: tapping پاسخ on a message aims the composer at it with a one-line excerpt', async () => {
    const world = await loaded({ comments: FIXTURE, session: SESSION });
    await openCard(world, 'r1');
    world.sheetInput().value = 'نوشته‌ی در جریان';
    msg(world, 'a1').querySelector('.sheet-reply-btn').click();
    const target = targetOf(world);
    assert.equal(target.querySelector('.sheet-quote-name').textContent, 'به مترجم اثر');
    const excerpt = target.querySelector('.sheet-quote-text');
    assert.equal(excerpt.textContent, 'پاسخ مترجم');
    assert.equal(excerpt.hidden, false);
    const cancel = target.querySelector('.comments-sheet-target-cancel');
    assert.equal(cancel.hidden, false);
    assert.equal(cancel.getAttribute('aria-label'), 'لغو پاسخ');
    assert.equal(world.doc.activeElement, world.sheetInput(), 'the keyboard comes up');
    assert.equal(world.sheetInput().value, 'نوشته‌ی در جریان', 'typed text survives the aim');

    /* A staff parent is addressed by its role wording in the target too. */
    const staff = [
        { id: 'm1', name: 'خواننده‌ی یک', text: 'ریشه', date: '۱ مهر', timestamp: 1000, parentId: null, likes: 0, role: null },
        { id: 'm2', name: 'همکار', text: 'پاسخ رسمی', date: '۲ مهر', timestamp: 2000, parentId: 'm1', likes: 0, role: 'admin' }
    ];
    const staffWorld = await loaded({ comments: staff, session: SESSION });
    await openCard(staffWorld, 'm1');
    msg(staffWorld, 'm2').querySelector('.sheet-reply-btn').click();
    assert.equal(targetOf(staffWorld).querySelector('.sheet-quote-name').textContent, 'به نشر اسب');
});

test('R5: the X returns to the root default, keeps the text and refocuses the input', async () => {
    const world = await loaded({ comments: FIXTURE, session: SESSION });
    await openCard(world, 'r1');
    msg(world, 'a1').querySelector('.sheet-reply-btn').click();
    world.sheetInput().value = 'متنی که نمی‌پرد';
    targetOf(world).querySelector('.comments-sheet-target-cancel').click();
    const target = targetOf(world);
    assert.equal(target.querySelector('.sheet-quote-name').textContent, 'به خواننده‌ی یک');
    assert.ok(target.querySelector('.sheet-quote-text').hidden, 'the excerpt goes');
    assert.ok(target.querySelector('.comments-sheet-target-cancel').hidden, 'the X goes');
    assert.equal(world.sheetInput().value, 'متنی که نمی‌پرد', 'the draft stays');
    assert.equal(world.doc.activeElement, world.sheetInput(), 'focus returns to the input');
});

test('R6: the root’s own پاسخ returns the composer to the default', async () => {
    const world = await loaded({ comments: FIXTURE, session: SESSION });
    await openCard(world, 'r1');
    msg(world, 'a1').querySelector('.sheet-reply-btn').click();
    assert.equal(targetOf(world).querySelector('.sheet-quote-name').textContent, 'به مترجم اثر');
    msg(world, 'r1').querySelector('.sheet-reply-btn').click();
    const target = targetOf(world);
    assert.equal(target.querySelector('.sheet-quote-name').textContent, 'به خواننده‌ی یک');
    assert.ok(target.querySelector('.sheet-quote-text').hidden);
    assert.ok(target.querySelector('.comments-sheet-target-cancel').hidden);
});

test('R7: closing and reopening the sheet resets the target to the root', async () => {
    const world = await loaded({ comments: FIXTURE, session: SESSION });
    await openCard(world, 'r1');
    msg(world, 'a1').querySelector('.sheet-reply-btn').click();
    world.sheet().querySelector('.comments-sheet-close').click();
    await world.flush(350);
    await openCard(world, 'r1');
    const target = targetOf(world);
    assert.equal(target.querySelector('.sheet-quote-name').textContent, 'به خواننده‌ی یک');
    assert.ok(target.querySelector('.sheet-quote-text').hidden);
    assert.ok(target.querySelector('.comments-sheet-target-cancel').hidden);
});

test('R8: the send posts to the selected message, or the root when nothing is selected', async () => {
    const world = await loaded({ comments: FIXTURE, session: SESSION });
    await openCard(world, 'r1');
    msg(world, 'a1').querySelector('.sheet-reply-btn').click();
    world.sheetInput().value = 'پاسخ به مترجم';
    world.sheetSend().click();
    await world.flush();
    let add = world.fetchCalls.filter((c) => c.url === '/api/comment/add').pop();
    assert.equal(add.body.parentId, 'a1', 'the reply belongs to the selected message');
    assert.equal(add.body.text, 'پاسخ به مترجم');
    assert.equal(targetOf(world).querySelector('.sheet-quote-name').textContent, 'به خواننده‌ی یک',
        'after a send the composer answers the root again');

    world.sheetInput().value = 'پاسخ به ریشه';
    world.sheetSend().click();
    await world.flush();
    add = world.fetchCalls.filter((c) => c.url === '/api/comment/add').pop();
    assert.equal(add.body.parentId, 'r1', 'the default still answers the root');
});

test('R9: tapping a quote scrolls its parent into view and flashes it briefly', async () => {
    const world = await loaded({ comments: FIXTURE });
    await openCard(world, 'r1');
    const quote = msg(world, 'a2').querySelector('.sheet-quote');
    assert.equal(quote.tagName, 'BUTTON', 'the quote is tappable');
    const parentRow = msg(world, 'a1');
    const calls = [];
    parentRow.scrollIntoView = (opts) => calls.push(opts);
    quote.click();
    assert.equal(calls.length, 1, 'the parent was scrolled to');
    assert.equal(calls[0].behavior, 'smooth');
    assert.ok(parentRow.classList.contains('is-flash'), 'the parent wears the brief highlight');
    await world.flush(1400);
    assert.equal(parentRow.classList.contains('is-flash'), false, 'the highlight fades on its own');
});

test('R10: with reduced motion the jump is instant, not smooth', async () => {
    const world = await loaded({ comments: FIXTURE, reducedMotion: true });
    await openCard(world, 'r1');
    const parentRow = msg(world, 'a1');
    const calls = [];
    parentRow.scrollIntoView = (opts) => calls.push(opts);
    msg(world, 'a2').querySelector('.sheet-quote').click();
    assert.equal(calls.length, 1);
    assert.equal(calls[0].behavior, 'auto', 'no smooth scroll when motion is reduced');
    assert.ok(parentRow.classList.contains('is-flash'), 'the highlight still marks the parent');
});

test('R11: a reply whose parent is missing renders no quote and breaks nothing', async () => {
    const comments = FIXTURE.concat([
        { id: 'o1', name: 'خواننده‌ی گم', text: 'دیدگاه یتیم', date: '۱ مهر', timestamp: 9000, parentId: 'ghost', likes: 0, role: null }
    ]);
    const world = await loaded({ comments });
    await openCard(world, 'r1');
    assert.deepEqual(world.messages().map((m) => m.dataset.commentId), ['r1', 'a1', 'a3', 'a2'],
        'the orphan joins no conversation');
    world.messages().forEach((m) => {
        const quote = m.querySelector('.sheet-quote');
        if (quote) assert.notEqual(quote.dataset.id, 'ghost', 'no quote points at a missing parent');
    });
    const js = read(JS);
    assert.ok(js.includes('if (!parent || !parent.parentId) return null;'),
        'the quote guard refuses a missing parent and the root alike');
});

test('R12: the composer shows the current name with the same pencil', async () => {
    const world = await loaded({ comments: FIXTURE, session: SESSION });
    await openCard(world, 'r1');
    const as = asOf(world);
    assert.ok(as, 'the name line sits in the composer');
    assert.equal(as.querySelector('.comments-sheet-as-name').textContent, 'خواننده‌ی آزمایش');
    const pencil = as.querySelector('.comments-sheet-as-pencil');
    assert.ok(pencil);
    assert.equal(pencil.getAttribute('aria-label'), 'تغییر نام');
    assert.equal(pencil.hidden, false);
});

test('R13: the sheet pencil turns the name into an input that edits the one field', async () => {
    const world = await loaded({ comments: FIXTURE, session: SESSION });
    await openCard(world, 'r1');
    const as = asOf(world);
    as.querySelector('.comments-sheet-as-pencil').click();
    const input = as.querySelector('.comments-sheet-as-input');
    assert.equal(input.hidden, false, 'the input appears in place');
    assert.equal(input.value, 'خواننده‌ی آزمایش');
    assert.equal(as.querySelector('.comments-sheet-as-name').hidden, true);
    assert.equal(as.querySelector('.comments-sheet-as-pencil').hidden, true);
    assert.equal(world.doc.activeElement, input, 'focus lands in the name input');
    input.value = 'یک خواننده‌ی قدیمی';
    fire(input, 'input');
    assert.equal(world.nameInput.value, 'یک خواننده‌ی قدیمی', '#comment-name stays the single source');
    input.blur();
    assert.equal(input.hidden, true, 'the input goes back');
    assert.equal(as.querySelector('.comments-sheet-as-name').hidden, false);
    assert.equal(as.querySelector('.comments-sheet-as-name').textContent, 'یک خواننده‌ی قدیمی');
    assert.equal(as.querySelector('.comments-sheet-as-pencil').hidden, false);
});

test('R14: the form pencil unlocks the account name and focuses it', async () => {
    const world = await loaded({ comments: FIXTURE, session: SESSION });
    world.writeBtn.click();
    const pencil = world.nameGroup.querySelector('.comment-name-pencil');
    assert.ok(pencil, 'the signed-in form carries the pencil');
    pencil.click();
    assert.equal(world.nameInput.readOnly, false, 'the field unlocks');
    assert.equal(world.doc.activeElement, world.nameInput);
    assert.ok(world.nameGroup.classList.contains('comment-name-editing'), 'the editing state shows');
    assert.equal(pencil.hidden, true, 'the pencil steps aside while editing');
    world.nameInput.value = 'نام تازه';
    fire(world.nameInput, 'input');
    await openCard(world, 'r1');
    assert.equal(asOf(world).querySelector('.comments-sheet-as-name').textContent, 'نام تازه',
        'the composer line follows the same value');
});

test('R15: the edited name rides on the next comment', async () => {
    const world = await loaded({ comments: FIXTURE, session: SESSION });
    await openCard(world, 'r1');
    const as = asOf(world);
    as.querySelector('.comments-sheet-as-pencil').click();
    const input = as.querySelector('.comments-sheet-as-input');
    input.value = 'نام ویرایش‌شده';
    fire(input, 'input');
    input.blur();
    world.sheetInput().value = 'متن پاسخ';
    world.sheetSend().click();
    await world.flush();
    const add = world.fetchCalls.find((c) => c.url === '/api/comment/add');
    assert.ok(add);
    assert.equal(add.body.name, 'نام ویرایش‌شده');
    assert.equal(add.body.parentId, 'r1');
});

test('R16: an empty name sends no name at all', async () => {
    const world = await loaded({ comments: FIXTURE, session: SESSION });
    await openCard(world, 'r1');
    world.nameInput.value = '';
    world.sheetInput().value = 'متن بی‌نام';
    world.sheetSend().click();
    await world.flush();
    const add = world.fetchCalls.find((c) => c.url === '/api/comment/add');
    assert.ok(add);
    assert.equal('name' in add.body, false, 'the key is absent and the worker falls back');
});

test('R17: a guest gets no name line; the login door keeps the draft', async () => {
    const world = await loaded({ comments: FIXTURE });
    await openCard(world, 'r1');
    assert.equal(asOf(world).hidden, true, 'the composer carries no name line for a guest');
    world.sheetInput().value = 'پاسخ مهمان';
    world.sheetSend().click();
    await world.flush();
    assert.equal(world.loginPrompts.length, 1, 'the guest door opens');
    world.signIn(SESSION);
    await world.flush();
    const add = world.fetchCalls.find((c) => c.url === '/api/comment/add');
    assert.ok(add, 'the draft posts after sign-in');
    assert.equal(add.body.name, 'خواننده‌ی آزمایش', 'the account name rides once signed in');
    assert.equal(add.body.text, 'پاسخ مهمان');
});

test('R18: the template carries the hidden pencil and the stylesheet speaks in tokens', () => {
    const section = sectionOf(read(WORK));
    assert.ok(section.includes('comment-name-pencil'), 'the form pencil is in the template');
    assert.ok(section.includes('aria-label="تغییر نام"'), 'its label is the owner wording');
    assert.ok(/<button[^>]*comment-name-pencil[^>]*hidden|<button[^>]*hidden[^>]*comment-name-pencil/.test(section),
        'the pencil waits hidden until a session arrives');

    const css = read(CSS);
    assert.ok(/\.comments-sheet-composer\s*\{[^}]*flex-direction:\s*column/.test(css),
        'the composer stacks target, name and input');
    assert.ok(/\.comments-sheet-row\s*\{[^}]*display:\s*flex/.test(css), 'the input and send share a row');
    assert.ok(/text-overflow:\s*ellipsis/.test(ruleBody(css, '.sheet-quote-text')), 'the excerpt clamps to one line');
    assert.ok(/white-space:\s*nowrap/.test(ruleBody(css, '.sheet-quote-text')));
    assert.ok(/\.sheet-message\.is-flash/.test(css), 'the flash state exists');
    assert.ok(/prefers-reduced-motion/.test(css), 'motion respects the reader');
    assert.ok(/display:\s*inline-flex/.test(ruleBody(css, '.reply-btn')), 'the reply action stays compact');
    assert.ok(/\.comments-sheet-target-cancel/.test(css), 'the cancel control is styled');
    assert.ok(/\.comments-sheet-as-input/.test(css), 'the in-place name input is styled');
});