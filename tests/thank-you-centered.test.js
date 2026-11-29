'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

const ROOT = path.join(__dirname, '..');
const read = (rel) => fs.readFileSync(path.join(ROOT, rel), 'utf8').replace(/\r\n/g, '\n');

const PAY_JS = 'js/src/16-premium-content-payments.js';
const PAYWALL_CSS = 'css/src/09-paywall.css';
const GIFT_CSS = 'css/src/40-gift.css';
const AUTH_CSS = 'css/src/17-magazine-auth.css';

const sliceBetween = (text, start, end) => {
    const from = text.indexOf(start);
    assert.notEqual(from, -1, `missing ${start}`);
    const to = text.indexOf(end, from);
    assert.notEqual(to, -1, `missing ${end}`);
    return text.slice(from, to);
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

/* finishPayment is the one function that paints the thanks; the slice ends at
   the next sibling so a match elsewhere in the file cannot satisfy a check. */
const finishPayment = () => sliceBetween(read(PAY_JS), 'const finishPayment =', 'const onPaymentLanded =');
const resetDialog = () => sliceBetween(read(PAY_JS), 'const resetPaymentDialog =', 'const selectedTierBtn =');

test('the thanks dialog wears its own modifier so other payment screens keep their shape', () => {
    const src = finishPayment();
    assert.match(src, /paymentModalOverlay\.classList\.add\('is-thanks'\)/,
        'the thanks screen does not mark the overlay');
    assert.match(src, /paymentModalOverlay\.classList\.remove\('is-thanks'\)/,
        'closing the thanks leaves the modifier behind');
    assert.match(resetDialog(), /paymentModalOverlay\.classList\.remove\('is-thanks'\)/,
        'reopening the checkout would inherit the centred thanks');
});

test('the thanks card is centred on the phone where the gift sheet takes the floor', () => {
    const thanks = ruleBlock(read(PAYWALL_CSS), '#payment-modal-overlay.is-thanks');
    assert.match(thanks, /align-items:\s*center;/,
        'the thanks overlay is not centred');

    const gift = read(GIFT_CSS);
    assert.match(gift, /@media \(max-width: 640px\)[\s\S]{0,400}#payment-modal-overlay\s*\{\s*align-items:\s*flex-end;/,
        'the gift sheet must keep rising from the floor');
});

test('the thanks dialog closes by X, by the backdrop and by Escape', () => {
    const src = finishPayment();
    assert.match(src, /thanksClose\.addEventListener\('click', closeThanks\)/,
        'the X does not close the thanks');
    assert.match(src, /e\.target === paymentModalOverlay/,
        'the backdrop does not close the thanks');
    assert.match(src, /e\.key === 'Escape'/,
        'Escape does not close the thanks');
});

test('focus enters the thanks and goes back to where the reader was', () => {
    const src = finishPayment();
    assert.match(src, /thanksClose\.focus\(/,
        'focus never enters the thanks dialog');
    assert.match(src, /paymentOpener/,
        'the opener is not remembered for the return');
    assert.match(src, /thanksFocus\.focus\(|main\.focus\(/,
        'closing the thanks does not return focus to the page');
});

test('the thank-you sentence is untouched', () => {
    assert.ok(read(PAY_JS).includes('امیدواریم از خواندن این اثر لذت ببرید. حمایت شما بسیار ارزشمند است. سپاسگزاریم. 💛'),
        'the owner-approved sentence changed');
});

test('the shared card keeps its mobile side margins and desktop cap', () => {
    const box = ruleBlock(read(AUTH_CSS), '.auth-modal-box');
    assert.match(box, /width:\s*90%;/, 'the card no longer keeps side margins on a phone');
    assert.match(box, /max-width:\s*400px;/, 'the card lost its desktop cap');
});
