'use strict';

/* The engagement card and the reading buttons, exactly as the owner approved
   in design-option-a-2026-11-09.html. Static contract tests: the markup, the
   state rules and the CSS are read as text, the same way the other template
   suites in this folder do it. */

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

const ROOT = path.join(__dirname, '..');
const read = (rel) => fs.readFileSync(path.join(ROOT, rel), 'utf8');

const WORK = 'templates/template.html';
const MAG = 'templates/magazine_template.html';
const CSS = 'css/src/34-content-pages.css';
const READER = 'js/src/14-e-reader-engine.js';
const PROXY = 'js/src/29-pre-launch-countdown.js';

const between = (text, start, end, label) => {
    const a = text.indexOf(start);
    assert.notEqual(a, -1, `missing start of ${label || start}: ${start}`);
    const b = end ? text.indexOf(end, a + start.length) : text.length;
    assert.notEqual(b, -1, `missing end of ${label || start}: ${end}`);
    return text.slice(a, b);
};

const ruleBlock = (css, selector) => {
    const start = css.indexOf(selector);
    assert.notEqual(start, -1, `selector not found: ${selector}`);
    const open = css.indexOf('{', start);
    const close = css.indexOf('}', open);
    assert.notEqual(open, -1, `opening brace not found: ${selector}`);
    assert.notEqual(close, -1, `closing brace not found: ${selector}`);
    return css.slice(open + 1, close);
};

const optionA = (css) => between(css, 'Engagement card: option A', null, 'option A CSS section');

test('A1: the work page has one card, counters first, numbers only', () => {
    const work = read(WORK);
    assert.equal(/class="icon-row/.test(work), false, 'the old counter row is gone');
    assert.ok(work.includes('<div class="engagement-card">'), 'the card exists');

    const counts = between(work, '<div class="engagement-counts">', '</div>', 'counts');
    assert.ok(counts.includes('id="view-count"'), 'the view count keeps its id');
    assert.ok(counts.includes('id="like-btn"'), 'the like control keeps its button id');
    assert.ok(counts.includes('id="like-count"'), 'the like count keeps its id');
    assert.ok(counts.includes('aria-label="پسندیدن"'), 'the like button stays named for screen readers');
    assert.ok(counts.includes('title="بازدید"'), 'the view counter keeps its title');

    /* NUMBERS ONLY: nothing a reader can see in this half is a word. The
       Persian that remains is inside attributes, which this strips. */
    const visible = counts.replace(/<[^>]*>/g, '').replace(/[—\s]/g, '');
    assert.equal(visible, '', `the counters must show numbers only, saw ${JSON.stringify(visible)}`);
});

test('A2: the bottom half is two equal auth-only cells with the owner icons', () => {
    const work = read(WORK);
    assert.ok(work.includes('<div class="engagement-toggle">'), 'the two-cell row exists');
    assert.ok(work.includes('<div class="read-state auth-required-element" id="read-state">'),
        'the read cell keeps its id and stays auth-only');
    assert.ok(work.includes('<div class="auth-required-element" id="shelf-pick">'),
        'the shelf cell keeps its id and stays auth-only');
    assert.ok(work.includes('id="mark-read-btn"') && work.includes('id="mark-read-text"'));
    assert.ok(work.includes('id="shelf-pick-btn"') && work.includes('id="shelf-pick-text"'));

    const readBtn = between(work, 'id="mark-read-btn"', '</button>', 'read button');
    assert.ok(readBtn.includes('<circle cx="12" cy="12" r="9">'), 'the read button carries the check-in-circle icon');

    /* One bookcase drawing, on both pages, in the button's own colour. The
       path is the owner's file, unchanged; only the wrapper attributes are
       ours. */
    for (const page of [work, read(MAG)]) {
        const shelfBtn = between(page, 'id="shelf-pick-btn"', '</button>', 'shelf button');
        assert.ok(shelfBtn.includes('viewBox="0 0 50 50"'), 'the shelf icon uses the owner\'s 50x50 viewBox');
        assert.ok(shelfBtn.includes('fill="currentColor"'), 'the shelf icon takes the button colour');
        assert.ok(shelfBtn.includes('aria-hidden="true"'), 'the shelf icon stays out of the accessibility tree');
        for (const part of ['M7.8125 3C7.335938 3.089844', 'L15 31L9 31 Z', 'M 25 11L30 11L30 31L25 31 Z', 'M 4 33L46 33L46 35L4 35 Z']) {
            assert.ok(shelfBtn.includes(part), `the shelf icon keeps the owner's path (${part})`);
        }
        assert.equal(shelfBtn.includes('#000000'), false, 'the fixed black fill is gone');
        assert.equal(/width="800px"|height="800px"/.test(shelfBtn), false, 'the source size attributes are gone');
    }

    /* About 21px, centred by the same inline-flex row as the label. */
    const size = ruleBlock(read(CSS), '.engagement-toggle .shelf-pick-btn svg');
    assert.match(size, /width:\s*21px;/, 'the shelf icon is about 21px wide');
    assert.match(size, /height:\s*21px;/, 'the shelf icon is about 21px tall');
    assert.match(ruleBlock(read(CSS), '.read-state-btn'), /align-items:\s*center;/, 'the icon and label share one axis');
});

test('A3: buy and sample appear only for a signed-in reader who does not own it', () => {
    const work = read(WORK);
    assert.ok(work.includes('<div class="engagement-actions"'), 'the actions block exists');
    assert.match(work, /\{% if is_premium %\}\s*<button type="button" id="buy-full-btn"/,
        'the full-copy button is premium-only');
    const buy = between(work, 'id="buy-full-btn"', '</button>', 'buy button');
    assert.ok(buy.includes('data-pl-buy'), 'buy uses the preorder buy proxy');
    assert.ok(buy.includes('خرید نسخه‌ی کامل'), 'the owner\'s label');
    assert.ok(buy.includes('<rect x="3" y="11"'), 'the buy button carries the lock icon');

    const actions = between(work, '<div class="engagement-actions"', '{% if is_upcoming and is_premium %}', 'actions');
    assert.ok(actions.includes('data-label-guest="{% if is_premium %}برای مطالعه‌ی نمونه و خرید وارد شوید یا ثبت‌نام کنید'),
        'the signed-out label is unchanged');
    assert.ok(actions.includes('data-label-member="{% if is_premium %}مطالعه‌ی نمونه{% else %}مطالعه‌ی رایگان{% endif %}"'),
        'a premium member is offered the sample by its own label');
    assert.ok(actions.includes('data-label-owner="مطالعه"'), 'the owner label is unchanged');
    assert.ok(actions.includes('id="enter-reading-mode"'), 'the sample button is the reader\'s existing button');
    assert.match(work, /\{% if is_reader_enabled and not is_upcoming %\}\s*<div class="engagement-actions"/,
        'nothing is offered on a page without the reader');

    /* The proxy is the paywall's own entry: 29 clicks the real button and 16
       wires it, so there is no second purchase flow. */
    assert.ok(read(PROXY).includes('[data-pl-buy]'), 'the proxy still listens for data-pl-buy');
    assert.ok(read(PROXY).includes("document.getElementById('purchase-premium-btn')"),
        'the proxy still clicks the paywall button');
    assert.ok(work.includes('id="purchase-premium-btn"'), 'the paywall keeps its own buy button');
});

test('A4: which buttons are shown is decided by the painted read state', () => {
    const css = read(CSS);
    assert.equal(ruleBlock(css, '.engagement-actions #buy-full-btn').includes('display: none'), true,
        'buy is hidden by default');
    const member = ruleBlock(css, '.engagement-actions[data-read-state="member"][data-premium="true"] #buy-full-btn');
    assert.ok(member.includes('display: flex'), 'a signed-in non-owner sees the full-copy button');
    const sample = ruleBlock(css, '.engagement-actions[data-read-state="member"][data-premium="true"] #enter-reading-mode');
    assert.ok(sample.includes('border: 1.5px solid var(--accent-ochre)'), 'the sample is the outline button');
    assert.ok(sample.includes('background: transparent'));

    const reader = read(READER);
    assert.ok(reader.includes("closest('.engagement-actions')"), 'the reader paints the action block');
    assert.ok(reader.includes('dataset.readState = state'), 'the state lands on the block as an attribute');
    assert.ok(reader.includes('[data-pl-buy]') && reader.includes('buy.disabled'),
        'a disabled buy button means the work is owned, and the reader button says so');
});

test('A5: the magazine keeps the counters as pills and drops the counter card', () => {
    const mag = read(MAG);
    assert.equal(/class="icon-row/.test(mag), false, 'the separate counters card is gone');
    const pills = between(mag, '<div class="meta-pills">', '</div>', 'meta pills');
    assert.ok(pills.includes('id="view-count"'), 'views become a pill');
    assert.ok(pills.includes('id="like-btn"') && pills.includes('id="like-count"'), 'likes become a pill');
    assert.ok(pills.includes('class="pill pill-count"'), 'the counter pills share the pill style');

    assert.equal(mag.includes('data-pl-buy'), false, 'the magazine never sells a copy');
    assert.equal(mag.includes('id="buy-full-btn"'), false, 'the magazine has no full-copy button');

    const card = between(mag, 'engagement-card engagement-card--magazine', '<!-- --- END: Magazine Article Header ---', 'magazine action card');
    assert.ok(card.includes('auth-required-element'), 'the card exists only for signed-in readers');
    assert.ok(card.includes('id="read-state"') && card.includes('id="shelf-pick"'));
    assert.equal(card.includes('id="view-count"'), false, 'the counters stay in the meta row');
    const summaryAt = mag.indexOf('<section class="work-summary"');
    const cardAt = mag.indexOf('engagement-card engagement-card--magazine');
    assert.ok(summaryAt !== -1 && cardAt > summaryAt, 'the action card sits below the summary');
});

test('A6: the card matches the approved measurements and stays token-coloured', () => {
    const css = read(CSS);
    const counts = ruleBlock(css, '.engagement-counts');
    assert.ok(counts.includes('gap: 32px;'));
    assert.ok(counts.includes('height: 46px;'));
    assert.ok(counts.includes('color: var(--text-secondary);'));
    const count = ruleBlock(css, '.engagement-count {');
    for (const rule of ['display: inline-flex;', 'align-items: center;', 'gap: 6px;', 'line-height: 1;']) {
        assert.ok(count.includes(rule), `counter alignment: ${rule}`);
    }
    assert.ok(ruleBlock(css, '.engagement-count svg').includes('width: 19px;'));

    // Three separate paths since 2026-11-26: read mark, «می‌خواهم مطالعه کنم», shelves.
    assert.ok(ruleBlock(css, '.engagement-toggle {').includes('grid-template-columns: repeat(3, minmax(0, 1fr));'));
    assert.ok(ruleBlock(css, '.engagement-toggle > #read-state,').includes('min-height: 48px;'),
        'each half is 48px tall');

    const active = ruleBlock(css, '.engagement-toggle .read-state-btn.is-done,');
    assert.ok(active.includes('background: var(--badge-paid-bg);'));
    assert.ok(active.includes('color: var(--accent-ochre-hover);'));
    assert.ok(css.includes('[data-theme="dark"] .engagement-toggle .read-state-btn.is-done'),
        'dark mode gets its own ochre text token');

    /* Logged out the card ends after the counters: no border, no reserved
       row. The line only exists while the body says someone is signed in. */
    assert.equal(ruleBlock(css, '.engagement-toggle {').includes('border-top'), false);
    assert.ok(ruleBlock(css, 'body.user-is-logged-in .engagement-toggle').includes('border-top'));

    const section = optionA(css);
    assert.equal(/#[0-9A-Fa-f]{3,6}/.test(section), false, 'no raw hex colours in the new section');
});

test('A7: the existing Persian labels and ids are untouched', () => {
    const work = read(WORK);
    for (const id of ['id="mark-read-text">مطالعه کرده‌اید؟', 'id="shelf-pick-text">افزودن به قفسه']) {
        assert.ok(work.includes(id), `work page keeps ${id}`);
    }
    const mag = read(MAG);
    for (const id of ['id="mark-read-text">مطالعه کرده‌اید؟', 'id="shelf-pick-text">افزودن به قفسه']) {
        assert.ok(mag.includes(id), `magazine keeps ${id}`);
    }
    const readState = read('js/src/33-read-state.js');
    assert.ok(readState.includes("'مطالعه کرده‌ام'"), 'the read state still says the existing words');
    assert.ok(readState.includes("'در قفسه‌های من'"), 'the shelf state still says the existing words');
});
