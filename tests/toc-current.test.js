'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { makeTocHarness } = require('./toc-current-harness');

const CSS_PATH = path.join(__dirname, '..', 'css', 'src', '26-home-hero.css');
const READER_SOURCE = fs.readFileSync(
    path.join(__dirname, '..', 'js', 'src', '14-e-reader-engine.js'),
    'utf8'
);
const CSS = fs.readFileSync(CSS_PATH, 'utf8');

const cssBlock = (selector) => {
    const start = CSS.indexOf(selector + ' {');
    if (start === -1) return '';
    const open = CSS.indexOf('{', start);
    const close = CSS.indexOf('}', open);
    return CSS.slice(open + 1, close);
};

const currentItems = (h) => h.items.filter((item) => item.classList.contains('is-current'));
const parentItems = (h) => h.items.filter((item) => item.classList.contains('is-current-parent'));
const ariaCurrentItems = (h) => h.items.filter((item) => item.getAttribute('aria-current') === 'true');

test('marks the chapter that contains the current paragraph, and only that item', () => {
    const h = makeTocHarness();
    h.addHeading(2, 'chapter-one');
    h.addParagraph('p-1');
    h.addHeading(2, 'chapter-two');
    h.addParagraph('p-2');
    h.addHeading(2, 'chapter-three');
    h.addParagraph('p-3');

    h.setPosition('p-2');
    h.openToc();

    assert.deepEqual(currentItems(h).map((item) => item.getAttribute('data-target')), ['chapter-two']);
    assert.deepEqual(ariaCurrentItems(h).map((item) => item.getAttribute('aria-current')), ['true']);
    assert.equal(parentItems(h).length, 0);
});

test('centers the current item inside the contents without moving the page', () => {
    const h = makeTocHarness({ documentScrollTop: 91 });
    for (let i = 1; i <= 20; i += 1) {
        h.addHeading(2, 'h-' + i);
        h.addParagraph('p-' + i);
    }

    h.setPosition('p-13');
    h.openToc();

    assert.equal(h.tocBody.scrollTop, 350);
    assert.equal(h.document.scrollingElement.scrollTop, 91);
    assert.equal(h.window.scrollY, 91);
    assert.ok(h.items.every((item) => item.scrollIntoViewCalls === 0));
    assert.ok(h.items.every((item) => item.focusCalls === 0));
});

test('clamps the contents scroll at the first and last item', () => {
    const h = makeTocHarness();
    for (let i = 1; i <= 20; i += 1) {
        h.addHeading(2, 'h-' + i);
        h.addParagraph('p-' + i);
    }

    h.setPosition('p-1');
    h.openToc();
    assert.equal(h.tocBody.scrollTop, 0);

    h.setPosition('p-20');
    h.closeToc();
    h.openToc();
    assert.equal(h.tocBody.scrollTop, 534);
    assert.equal(h.tocBody.scrollTop, h.tocBody.scrollHeight - h.tocBody.clientHeight);
});

test('marks the chapter for a persisted position when the tracker has none in memory', () => {
    const h = makeTocHarness({ position: 'p-2' });
    h.addHeading(2, 'chapter-one');
    h.addParagraph('p-1');
    h.addHeading(2, 'chapter-two');
    h.addParagraph('p-2');

    h.openToc();

    assert.deepEqual(currentItems(h).map((item) => item.getAttribute('data-target')), ['chapter-two']);
});

test('marks nothing when there is no position at all', () => {
    const h = makeTocHarness();
    h.addHeading(2, 'chapter-one', 'Chapter one');
    h.addParagraph('p-1');

    h.openToc();

    assert.equal(h.items.length, 1);
    assert.equal(currentItems(h).length, 0);
    assert.equal(parentItems(h).length, 0);
    assert.equal(ariaCurrentItems(h).length, 0);
    assert.equal(h.tocBody.scrollTop, 0);
});

test('marks nothing for a paragraph before the first chapter', () => {
    const h = makeTocHarness();
    h.addParagraph('p-intro');
    h.addHeading(2, 'chapter-one');
    h.addParagraph('p-1');

    h.setPosition('p-intro');
    h.openToc();

    assert.equal(currentItems(h).length, 0);
    assert.equal(h.tocBody.scrollTop, 0);
});

test('matches sibling chapters by id when they share the same title', () => {
    const h = makeTocHarness();
    h.addHeading(2, 'part-a', 'Part');
    h.addHeading(3, 'section-a', 'Section');
    h.addParagraph('p-a');
    h.addHeading(2, 'part-b', 'Part');
    h.addHeading(3, 'section-b', 'Section');
    h.addParagraph('p-b');

    h.setPosition('p-b');
    h.openToc();

    assert.deepEqual(currentItems(h).map((item) => item.getAttribute('data-target')), ['section-b']);
    assert.deepEqual(parentItems(h).map((item) => item.getAttribute('data-target')), ['part-b']);
    assert.equal(h.itemFor('section-a').classList.contains('is-current'), false);
    assert.equal(h.itemFor('section-a').classList.contains('is-current-parent'), false);
});

test('marks an item whose heading only got its id when the list was built', () => {
    const h = makeTocHarness();
    const heading = h.addHeading(2, '', 'Untitled chapter');
    h.addParagraph('p-1');

    h.setPosition('p-1');
    h.openToc();

    assert.equal(heading.id, 'toc-h-0');
    assert.deepEqual(currentItems(h).map((item) => item.getAttribute('data-target')), ['toc-h-0']);
});

test('never marks a locked row', () => {
    const h = makeTocHarness();
    h.addHeading(2, 'free-chapter');
    h.addParagraph('p-free');
    h.addLocked('h2', 'Locked chapter');
    h.addLocked('h3', 'Locked subchapter');

    h.setPosition('p-free');
    h.openToc();

    assert.deepEqual(currentItems(h).map((item) => item.getAttribute('data-target')), ['free-chapter']);
    const lockedItems = h.items.filter((item) => item.classList.contains('is-locked'));
    assert.equal(lockedItems.length, 2);
    assert.ok(lockedItems.every((item) => item.getAttribute('aria-current') === null));
    assert.ok(lockedItems.every((item) => !item.classList.contains('is-current-parent')));
});

test('marks h4 as current and h3 and h2 as parents inside a nested chapter', () => {
    const h = makeTocHarness();
    h.addHeading(2, 'part');
    h.addHeading(3, 'chapter');
    h.addHeading(4, 'section');
    h.addParagraph('p-deep');

    h.setPosition('p-deep');
    h.openToc();

    assert.deepEqual(currentItems(h).map((item) => item.getAttribute('data-target')), ['section']);
    assert.deepEqual(parentItems(h).map((item) => item.getAttribute('data-target')), ['part', 'chapter']);
    assert.equal(h.itemFor('section').getAttribute('aria-current'), 'true');
    assert.equal(h.itemFor('chapter').getAttribute('aria-current'), null);
    assert.equal(h.itemFor('part').getAttribute('aria-current'), null);
});

test('handles a skipped level from h2 straight to h4', () => {
    const h = makeTocHarness();
    h.addHeading(2, 'part');
    h.addHeading(4, 'section');
    h.addParagraph('p-deep');

    h.setPosition('p-deep');
    h.openToc();

    assert.deepEqual(currentItems(h).map((item) => item.getAttribute('data-target')), ['section']);
    assert.deepEqual(parentItems(h).map((item) => item.getAttribute('data-target')), ['part']);
    assert.equal(ariaCurrentItems(h).length, 1);
});

test('clears the old current chapter and parents when the reader moves, and marks only on open', () => {
    const h = makeTocHarness();
    h.addHeading(2, 'part-a');
    h.addHeading(3, 'section-a');
    h.addParagraph('p-a');
    h.addHeading(2, 'part-b');
    h.addHeading(3, 'section-b');
    h.addParagraph('p-b');

    h.setPosition('p-a');
    h.openToc();
    assert.deepEqual(currentItems(h).map((item) => item.getAttribute('data-target')), ['section-a']);
    assert.deepEqual(parentItems(h).map((item) => item.getAttribute('data-target')), ['part-a']);

    h.setPosition('p-b');
    assert.deepEqual(currentItems(h).map((item) => item.getAttribute('data-target')), ['section-a']);

    h.closeToc();
    h.openToc();
    assert.deepEqual(currentItems(h).map((item) => item.getAttribute('data-target')), ['section-b']);
    assert.deepEqual(parentItems(h).map((item) => item.getAttribute('data-target')), ['part-b']);
    assert.equal(h.itemFor('section-a').classList.contains('is-current'), false);
    assert.equal(h.itemFor('part-a').classList.contains('is-current-parent'), false);
});

test('includes and marks a chapter that arrived after the list was first built', () => {
    const h = makeTocHarness();
    h.addHeading(2, 'chapter-one');
    h.addParagraph('p-1');

    h.setPosition('p-1');
    h.openToc();
    assert.deepEqual(currentItems(h).map((item) => item.getAttribute('data-target')), ['chapter-one']);

    h.closeToc();
    h.addHeading(2, 'chapter-two');
    h.addParagraph('p-2');
    h.setPosition('p-2');
    h.openToc();

    assert.ok(h.itemFor('chapter-two'), 'the new heading must be in the rebuilt list');
    assert.deepEqual(currentItems(h).map((item) => item.getAttribute('data-target')), ['chapter-two']);
});

test('marks nothing and does not scroll when the saved paragraph is not in the DOM', () => {
    const h = makeTocHarness();
    h.addHeading(2, 'chapter-one');
    h.addParagraph('p-1');

    h.setPosition('p-not-rendered');
    h.openToc();

    assert.equal(currentItems(h).length, 0);
    assert.equal(h.tocBody.scrollTop, 0);
});

test('keeps the existing jump-and-close behavior on a marked item', () => {
    assert.ok(READER_SOURCE.includes(
        "if (!item.dataset.locked) return jumpToParagraph(item.getAttribute('data-target'));"
    ));
    assert.ok(READER_SOURCE.includes('closeAllBarMenus();'));

    const h = makeTocHarness();
    h.addHeading(2, 'chapter-one');
    h.addParagraph('p-1');
    h.addHeading(2, 'chapter-two');
    h.addParagraph('p-2');
    h.setPosition('p-2');
    h.openToc();

    const current = h.itemFor('chapter-two');
    assert.ok(current.classList.contains('is-current'));
    h.clickItem(current);

    assert.equal(h.lastJump(), 'chapter-two');
    assert.equal(h.sheet.classList.contains('active'), false);
});

test('real sample structure: front matter, two free chapters, locked tail', () => {
    const h = makeTocHarness();
    h.addHeading(2, 'front-one', 'Front matter one');
    h.addParagraph('p-front-one');
    h.addHeading(2, 'front-two', 'Front matter two');
    h.addParagraph('p-front-two');
    h.addHeading(2, 'front-three', 'Front matter three');
    h.addParagraph('p-front-three');
    h.addHeading(2, 'chapter-one', 'Chapter one');
    h.addParagraph('p-chapter-one');
    h.addHeading(2, 'chapter-two', 'Chapter two');
    for (let i = 1; i <= 5; i += 1) h.addParagraph('p-chapter-two-' + i);
    h.addLocked('h2', 'Chapter three');
    h.addLocked('h2', 'Chapter four');
    h.addLocked('h3', 'Notes');

    h.setPosition('p-front-two');
    h.openToc();
    assert.deepEqual(currentItems(h).map((item) => item.getAttribute('data-target')), ['front-two']);

    h.closeToc();
    h.setPosition('p-chapter-two-5');
    h.openToc();
    assert.deepEqual(currentItems(h).map((item) => item.getAttribute('data-target')), ['chapter-two']);
    assert.equal(ariaCurrentItems(h).length, 1);

    const lockedItems = h.items.filter((item) => item.classList.contains('is-locked'));
    assert.equal(lockedItems.length, 3);
    assert.ok(lockedItems.every((item) => item.getAttribute('aria-current') === null));
    assert.ok(lockedItems.every((item) => !item.classList.contains('is-current')));
});

test('ships the current marker in CSS without relying on colour alone', () => {
    const base = cssBlock('.toc-item');
    assert.match(base, /position:\s*relative/);

    assert.ok(CSS.includes('.toc-item.is-current,'));
    assert.ok(CSS.includes('.toc-item[aria-current="true"]'));

    const current = CSS.slice(
        CSS.indexOf('.toc-item.is-current,'),
        CSS.indexOf('}', CSS.indexOf('.toc-item.is-current,'))
    );
    assert.match(current, /color:/);
    assert.match(current, /background-color:/);

    const bar = cssBlock('.toc-item.is-current::before');
    assert.match(bar, /position:\s*absolute/);
    assert.match(bar, /inset-inline-start:/);
    assert.match(bar, /inline-size:\s*3px/);
    assert.match(bar, /background:/);
    assert.doesNotMatch(bar, /(?:^|[;\s])(?:left|right)\s*:/);

    const parent = cssBlock('.toc-item.is-current-parent');
    assert.notEqual(parent, '');
    assert.doesNotMatch(parent, /aria-current/);
    assert.doesNotMatch(parent, /::before/);
});

test('keeps h4 deeper than h3 with logical indents, and locked levels use those classes', () => {
    const h3 = cssBlock('.toc-level-h3');
    const h4 = cssBlock('.toc-level-h4');
    assert.match(h3, /padding-inline-start:\s*28px/);
    assert.match(h4, /padding-inline-start:\s*44px/);
    assert.doesNotMatch(h3, /padding-right/);
    assert.doesNotMatch(h4, /padding-right/);

    const h3Indent = Number(h3.match(/padding-inline-start:\s*(\d+)px/)[1]);
    const h4Indent = Number(h4.match(/padding-inline-start:\s*(\d+)px/)[1]);
    assert.ok(h4Indent > h3Indent);

    assert.ok(READER_SOURCE.includes('toc-level-${h.level}'),
        'locked rows must carry the level class their indent comes from');
});
