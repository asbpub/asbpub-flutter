'use strict';

/* Name-field polish: the pencil rides inside the field so the name box
   keeps the textarea's width; a guest gets no name line at all in the
   sheet (the login door owns naming); a session re-apply locks the field
   without leaving the editing state behind, and keeps the name the reader
   typed; the pending note carries the owner's exact wording. */

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

const { makeWorld, load, fire, SESSION, FIXTURE } = require('./comments-sheet-harness');

const ROOT = path.join(__dirname, '..');
const read = (rel) => fs.readFileSync(path.join(ROOT, rel), 'utf8');

const loaded = async (options = {}) => {
    const world = makeWorld(options);
    load(world);
    await world.flush();
    return world;
};

const openCard = async (world, id) => {
    world.card(id).click();
    await world.flush();
};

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

test('P1: the pencil and the name input share one field wrapper in both worlds', async () => {
    const member = await loaded({ comments: FIXTURE, session: SESSION });
    const field = member.nameGroup.querySelector('.comment-name-field');
    assert.ok(field, 'the signed-in form wraps the name in a field');
    assert.equal(member.nameInput.parentNode, field, 'the input lives in the field');
    assert.ok(field.querySelector('.comment-name-pencil'), 'the pencil lives in the same field');
    assert.equal(field.parentNode, member.nameGroup);
    assert.ok(!field.querySelector('label'), 'the label keeps its own row above');

    const guest = await loaded({ comments: FIXTURE });
    const guestField = guest.nameGroup.querySelector('.comment-name-field');
    assert.ok(guestField, 'the guest form gets the same wrapper');
    assert.equal(guest.nameInput.parentNode, guestField);
});

test('P2: the stylesheet parks the pencil inside the field and drops the split grid', () => {
    const css = read('css/src/12-comments.css');
    const field = ruleBody(css, '.comment-name-field');
    assert.ok(/position:\s*relative/.test(field), 'the field is the positioning context');
    const pencil = ruleBody(css, '.comment-name-pencil');
    assert.ok(/position:\s*absolute/.test(pencil), 'the pencil overlays the field');
    assert.ok(/inset-inline-end:/.test(pencil), 'at its inline-end');
    assert.equal(/grid-template-columns:\s*1fr auto/.test(css), false, 'the name row no longer splits');
    const lockedPad = ruleBody(css, '.comment-name-locked .form-control');
    assert.ok(/padding-inline-end:/.test(lockedPad), 'locked text keeps clear of the pencil');
    const editing = ruleBody(css, '.comment-name-editing .form-control');
    assert.ok(/border-color:\s*var\(--clr-ochre\)/.test(editing), 'the editing border stays on the field');

    const section = sectionOf(read('templates/template.html'));
    const at = section.indexOf('comment-name-field');
    assert.notEqual(at, -1, 'the template carries the wrapper');
    const inputAt = section.indexOf('id="comment-name"');
    const pencilAt = section.indexOf('comment-name-pencil');
    const closeAt = section.indexOf('</div>', pencilAt);
    assert.ok(at < inputAt && inputAt < pencilAt && pencilAt < closeAt,
        'input and pencil sit inside the wrapper');
});

test('P3: a guest gets no name line at all in the sheet composer', async () => {
    const world = await loaded({ comments: FIXTURE });
    await openCard(world, 'r1');
    const as = asOf(world);
    assert.equal(as.hidden, true, 'no empty input, no pencil, no name for a guest');
});

test('P4: signing in brings the name line back with the account name and pencil', async () => {
    const world = await loaded({ comments: FIXTURE });
    await openCard(world, 'r1');
    assert.equal(asOf(world).hidden, true);
    world.signIn(SESSION);
    await world.flush();
    const as = asOf(world);
    assert.equal(as.hidden, false, 'the line appears once signed in');
    assert.equal(as.querySelector('.comments-sheet-as-name').textContent, 'خواننده‌ی آزمایش');
    assert.equal(as.querySelector('.comments-sheet-as-pencil').hidden, false);
    assert.equal(as.querySelector('.comments-sheet-as-input').hidden, true);
});

test('P5: signing out hides the name line again', async () => {
    const world = await loaded({ comments: FIXTURE, session: SESSION });
    await openCard(world, 'r1');
    assert.equal(asOf(world).hidden, false);
    world.signOut();
    await world.flush();
    assert.equal(asOf(world).hidden, true);
});

test('P6: a named reader still gets name and pencil, input hidden', async () => {
    const world = await loaded({ comments: FIXTURE, session: SESSION });
    await openCard(world, 'r1');
    const as = asOf(world);
    assert.equal(as.querySelector('.comments-sheet-as-input').hidden, true);
    assert.equal(as.querySelector('.comments-sheet-as-name').textContent, 'خواننده‌ی آزمایش');
    assert.equal(as.querySelector('.comments-sheet-as-pencil').hidden, false);
});

test('P7: a session re-apply locks the field, clears the editing state, keeps the typed name', async () => {
    const world = await loaded({ comments: FIXTURE, session: SESSION });
    const pencil = world.nameGroup.querySelector('.comment-name-pencil');
    pencil.click();
    world.nameInput.value = 'یک خواننده‌ی قدیمی';
    assert.equal(world.nameInput.readOnly, false);
    world.signIn(SESSION);
    await world.flush();
    assert.equal(world.nameInput.readOnly, true, 'locked again');
    assert.equal(world.nameGroup.classList.contains('comment-name-editing'), false, 'the editing class is gone');
    assert.equal(pencil.hidden, false, 'the pencil is back');
    assert.equal(world.nameInput.value, 'یک خواننده‌ی قدیمی', 'the typed name survives');
});

test('P8: after a submit the re-apply keeps the typed name and the locked resting state', async () => {
    const world = await loaded({ comments: FIXTURE, session: SESSION });
    const pencil = world.nameGroup.querySelector('.comment-name-pencil');
    pencil.click();
    world.nameInput.value = 'یک خواننده‌ی قدیمی';
    world.textInput.value = 'متن دیدگاه آزمایشی';
    world.form.dispatchEvent(new world.sandbox.Event('submit', { cancelable: true }));
    await world.flush(60);
    assert.equal(world.nameInput.value, 'یک خواننده‌ی قدیمی', 'reset must not hand the name back to the account');
    assert.equal(world.nameInput.readOnly, true);
    assert.equal(world.nameGroup.classList.contains('comment-name-editing'), false);
    assert.equal(pencil.hidden, false);
});

test('P9: signing out returns the form to a guest field without a pencil', async () => {
    const world = await loaded({ comments: FIXTURE, session: SESSION });
    world.signOut();
    await world.flush();
    assert.notEqual(world.nameInput.readOnly, true);
    const pencil = world.nameGroup.querySelector('.comment-name-pencil');
    assert.ok(pencil.hidden);
    assert.equal(world.nameGroup.classList.contains('comment-name-editing'), false);
});

test('P10: the pending note carries the owner’s exact wording on card and in sheet', async () => {
    const world = await loaded({ comments: FIXTURE, session: SESSION });
    world.textInput.value = 'متن دیدگاه آزمایشی';
    world.form.dispatchEvent(new world.sandbox.Event('submit', { cancelable: true }));
    await world.flush(60);
    const note = world.card('pending-1').querySelector('.comment-pending-note');
    assert.ok(note, 'the pending card carries its note');
    assert.equal(note.textContent, 'دیدگاه شما در حال ثبت است…');

    await openCard(world, 'pending-1');
    const sheetNote = world.messages()[0].querySelector('.comment-pending-note');
    assert.ok(sheetNote, 'the sheet root carries the same note');
    assert.equal(sheetNote.textContent, 'دیدگاه شما در حال ثبت است…');

    const js = read('js/src/09-interactive-comments-system.js');
    assert.equal(js.includes('دیدگاه شدن'), false, 'the old typo is gone from both surfaces');
});
