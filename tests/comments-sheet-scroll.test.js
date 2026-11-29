'use strict';

/* The two sheet scroll fixes: the page behind the open sheet must be
   locked with the site's shared asb-modal-lock mechanism (plus the
   reader's own scroll root), and the message list must show its
   scrollbar on the right while everything inside stays right-to-left.
   Behavioral tests run the real module in the comments-sheet harness;
   the direction contract reads the stylesheet as text. */

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

const { makeWorld, load, FIXTURE } = require('./comments-sheet-harness');

const ROOT = path.join(__dirname, '..');
const read = (rel) => fs.readFileSync(path.join(ROOT, rel), 'utf8');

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
    assert.ok(world.sheet(), 'the sheet is up');
};

const closeSheet = async (world) => {
    const btn = world.sheet().querySelector('.comments-sheet-close');
    assert.ok(btn, 'the sheet offers its close button');
    btn.click();
    await world.flush();
};

/* The body of the first rule whose selector matches exactly, so
   .comments-sheet-messages never answers for its ::-webkit-scrollbar or
   > * relatives. */
const ruleBody = (css, selector) => {
    const escaped = selector.replace(/[.*+?^${}()|[\]\\]/g, '\\$&').replace(/\s+/g, '\\s*');
    const m = css.match(new RegExp(escaped + '\\s*\\{([^}]*)\\}'));
    return m ? m[1] : null;
};

/* --- the lock while the sheet is open --- */

test('S1: opening the sheet applies the shared asb-modal-lock class', async () => {
    const world = await loaded({ comments: FIXTURE });
    await openCard(world, 'r1');
    assert.equal(world.doc.body.classList.contains('asb-modal-lock'), true,
        'the same lock every other modal uses');
});

test('S2: opening the sheet stills the reader scroll root inline', async () => {
    const world = await loaded({ comments: FIXTURE });
    await openCard(world, 'r1');
    assert.equal(world.teaser.style.overflow, 'hidden',
        '#content-teaser is the scroller in reading mode');
});

test('S3: a pre-existing body inline overflow is left untouched while open', async () => {
    const world = await loaded({ comments: FIXTURE });
    world.doc.body.style.overflow = 'scroll';
    await openCard(world, 'r1');
    assert.equal(world.doc.body.style.overflow, 'scroll',
        'the lock is a class, not an inline body style');
});

test('S4: the lock is re-asserted if another dialog drops it while the sheet is open', async () => {
    const world = await loaded({ comments: FIXTURE });
    await openCard(world, 'r1');
    /* The sign-in box removes the class unconditionally when it closes;
       the sheet is still up and must take the lock back. */
    world.doc.body.classList.remove('asb-modal-lock');
    await world.flush();
    assert.equal(world.doc.body.classList.contains('asb-modal-lock'), true,
        'the page stays locked under the open sheet');
});

test('S5: the lock applies on pages without a reader scroll root', async () => {
    const world = makeWorld({ comments: FIXTURE });
    world.teaser.remove();
    load(world);
    await world.flush();
    await openCard(world, 'r1');
    assert.equal(world.doc.body.classList.contains('asb-modal-lock'), true,
        'magazine and flash pages lock too, without a teaser to still');
});

/* --- the scrollbar side and the layout shift on desktop --- */

test('S6: the message list flips direction for a right-side scrollbar, content stays RTL', () => {
    const css = read('css/src/12-comments.css');
    const scroller = ruleBody(css, '.comments-sheet-messages');
    assert.ok(scroller, '.comments-sheet-messages has its own rule');
    assert.match(scroller, /direction:\s*ltr/, 'the scroller runs ltr so its scrollbar sits right');
    const inner = ruleBody(css, '.comments-sheet-messages > *');
    assert.ok(inner, 'a direct-child rule restores the content direction');
    assert.match(inner, /direction:\s*rtl/, 'every child keeps the right-to-left layout');
});

test('S7: opening pads the root by the width of the scrollbar the lock hides', async () => {
    const world = await loaded({ comments: FIXTURE });
    /* scrollbar-gutter: stable reserves nothing under overflow:hidden in
       current Chromium, so the module must measure and pad itself. */
    world.window.innerWidth = 1280;
    world.doc.documentElement.clientWidth = 1270;
    await openCard(world, 'r1');
    assert.equal(world.doc.documentElement.style.paddingRight, '10px',
        'the vanished scrollbar width is held as root padding, no layout shift');
});

/* --- guards: behavior that must hold before and after the fix --- */

test('S8: closing removes the lock and restores the reader root\'s prior inline overflow', async () => {
    const world = await loaded({ comments: FIXTURE });
    world.teaser.style.overflow = 'auto';
    await openCard(world, 'r1');
    await closeSheet(world);
    assert.equal(world.doc.body.classList.contains('asb-modal-lock'), false, 'the lock is gone');
    assert.equal(world.teaser.style.overflow, 'auto', 'the reader root is exactly as it was');
});

test('S9: closing restores a pre-existing body inline overflow exactly', async () => {
    const world = await loaded({ comments: FIXTURE });
    world.doc.body.style.overflow = 'scroll';
    await openCard(world, 'r1');
    await closeSheet(world);
    assert.equal(world.doc.body.style.overflow, 'scroll', 'the body style is back as it was');
});

test('S10: opening and closing never move the page or the reader scroll position', async () => {
    const world = await loaded({ comments: FIXTURE });
    world.window.scrollY = 600;
    world.teaser.scrollTop = 500;
    await openCard(world, 'r1');
    assert.equal(world.window.scrollY, 600, 'the page did not move on open');
    assert.equal(world.teaser.scrollTop, 500, 'the reader did not move on open');
    await closeSheet(world);
    assert.equal(world.window.scrollY, 600, 'the page did not move on close');
    assert.equal(world.teaser.scrollTop, 500, 'the reader did not move on close');
});

test('S11: after close, an external class removal is not re-asserted', async () => {
    const world = await loaded({ comments: FIXTURE });
    await openCard(world, 'r1');
    await closeSheet(world);
    world.doc.body.classList.remove('asb-modal-lock');
    await world.flush();
    assert.equal(world.doc.body.classList.contains('asb-modal-lock'), false,
        'the sheet no longer owns the lock once it is closed');
});

test('S12: the message list keeps its own scroll containment', () => {
    const css = read('css/src/12-comments.css');
    const scroller = ruleBody(css, '.comments-sheet-messages');
    assert.ok(scroller, '.comments-sheet-messages has its own rule');
    assert.match(scroller, /overscroll-behavior:\s*contain/,
        'a scroll at the list end never chains outward');
});

test('S13: the shared lock mechanism the sheet reuses exists in the reader stylesheet', () => {
    const css = read('css/src/21-reader-annotations.css');
    assert.match(css, /body\.asb-modal-lock\s*\{[^}]*overflow:\s*hidden/,
        'the body half of the shared lock');
    assert.match(css, /html:has\(body\.asb-modal-lock\)\s*\{[^}]*overflow:\s*hidden/,
        'the root half, needed because html owns overflow-x: clip');
});

test('S14: closing restores a pre-existing root padding-right exactly', async () => {
    const world = await loaded({ comments: FIXTURE });
    world.window.innerWidth = 1280;
    world.doc.documentElement.clientWidth = 1270;
    world.doc.documentElement.style.paddingRight = '4px';
    await openCard(world, 'r1');
    await closeSheet(world);
    assert.equal(world.doc.documentElement.style.paddingRight, '4px',
        'the compensation is the sheet\'s to give back, not to overwrite');
});

test('S15: with no scrollbar to hide, opening adds no root padding', async () => {
    const world = await loaded({ comments: FIXTURE });
    world.window.innerWidth = 1280;
    world.doc.documentElement.clientWidth = 1280;
    await openCard(world, 'r1');
    assert.equal(world.doc.documentElement.style.paddingRight, '',
        'overlay scrollbars reserve nothing, so nothing is compensated');
    await closeSheet(world);
    assert.equal(world.doc.documentElement.style.paddingRight, '',
        'and closing leaves it that way');
});