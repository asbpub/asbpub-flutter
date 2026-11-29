'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { makeWorld, load, attachProxy, pressKey } = require('./tier-chooser-harness');

const ROOT = path.join(__dirname, '..');
const read = (rel) => fs.readFileSync(path.join(ROOT, rel), 'utf8');

const between = (text, start, end) => {
    const from = text.indexOf(start);
    assert.notEqual(from, -1, `missing start marker: ${start}`);
    const to = text.indexOf(end, from + start.length);
    assert.notEqual(to, -1, `missing end marker: ${end}`);
    return text.slice(from + start.length, to);
};

const litTier = (world) => {
    /* This is the exact expression 16-premium-content-payments.js uses. */
    return world.doc.querySelector('.paywall-tier-btn.active');
};

test('C1: a special tier chosen outside is the tier the purchase carries', () => {
    const world = makeWorld();
    load(world);
    attachProxy(world);

    world.outside.click();
    assert.equal(world.proxyClicks, 0, 'the outside press must not jump straight into the purchase');
    assert.equal(world.chooser.classList.contains('active'), true, 'the chooser is open');

    const special = world.body.querySelectorAll('.paywall-tier-btn')
        .find((btn) => btn.dataset.tier === 'special' && btn.dataset.lane === 'rial');
    assert.ok(special, 'the chooser offers the domestic special tier');
    special.click();
    assert.equal(world.confirm.textContent, world.realBuy.innerText,
        'the confirm wears the paywall buy button\'s label');

    world.confirm.click();
    assert.equal(world.chooser.classList.contains('active'), false, 'the chooser closes on confirm');
    const chosen = litTier(world);
    assert.equal(chosen.dataset.tier, 'special', 'the purchase reads the special tier');
    assert.equal(chosen.dataset.lane, 'rial', 'the purchase reads the domestic lane');
    assert.equal(world.buys, 1, 'confirm continues into the paywall purchase flow');
});

test('C2: the untouched default buys the base tier, as it is preselected', () => {
    const world = makeWorld();
    load(world);
    attachProxy(world);

    world.outside.click();
    const preselected = world.body.querySelector('.paywall-tier-btn.active');
    assert.ok(preselected, 'one card is lit when the chooser opens');
    assert.equal(preselected.dataset.tier, 'base');
    assert.equal(preselected.dataset.lane, 'rial');

    world.confirm.click();
    const chosen = litTier(world);
    assert.equal(chosen.dataset.tier, 'base');
    assert.equal(chosen.dataset.lane, 'rial');
    assert.equal(world.buys, 1);
});

test('C3: the euro special tier carries its lane out of the chooser', () => {
    const world = makeWorld();
    load(world);
    attachProxy(world);

    world.outside.click();
    const special = world.body.querySelectorAll('.paywall-tier-btn')
        .find((btn) => btn.dataset.tier === 'special' && btn.dataset.lane === 'eur');
    special.click();
    world.confirm.click();

    const chosen = litTier(world);
    assert.equal(chosen.dataset.tier, 'special');
    assert.equal(chosen.dataset.lane, 'eur');
    assert.equal(world.buys, 1);
});

test('C4: a one-price work has no chooser and keeps the straight purchase path', () => {
    const world = makeWorld({ twoTiers: false, chooser: false });
    load(world);
    attachProxy(world);

    world.outside.click();
    assert.equal(world.doc.getElementById('tier-chooser-overlay'), null);
    assert.equal(world.proxyClicks, 1, 'the proxy still receives the press');
    assert.equal(world.buys, 0, 'the proxy decides what happens next, as today');
});

test('C5: X, the backdrop and Escape all close, and focus goes back outside', () => {
    for (const close of ['button', 'backdrop', 'escape']) {
        const world = makeWorld();
        load(world);
        attachProxy(world);

        world.outside.focus();
        world.outside.click();
        assert.equal(world.doc.activeElement, world.body.querySelector('.paywall-tier-btn.active'),
            'opening puts focus on the lit card');

        if (close === 'button') world.closeBtn.click();
        else if (close === 'backdrop') world.chooser.click();
        else pressKey(world, 'Escape');

        assert.equal(world.chooser.classList.contains('active'), false, `${close} closes the chooser`);
        assert.equal(world.doc.activeElement, world.outside, `${close} returns focus to the opener`);
        assert.equal(world.buys, 0, `${close} does not buy`);
        assert.equal(world.proxyClicks, 0, `${close} does not fall through to the proxy`);
    }
});

test('C6: Tab stays inside the chooser', () => {
    const world = makeWorld();
    load(world);
    world.outside.click();

    world.confirm.focus();
    pressKey(world, 'Tab');
    assert.equal(world.doc.activeElement, world.closeBtn, 'Tab from the last stop wraps to the first');

    pressKey(world, 'Tab', true);
    assert.equal(world.doc.activeElement, world.confirm, 'Shift+Tab from the first wraps to the last');
});

test('C7: the template gates the chooser to two-tier works and reuses the paywall', () => {
    const work = read('templates/template.html');
    assert.equal(work.split('id="tier-chooser-overlay"').length - 1, 1, 'exactly one chooser');

    const at = work.indexOf('id="tier-chooser-overlay"');
    const gate = work.slice(work.lastIndexOf('{% if', at), at);
    assert.match(gate, /special_price and special_price > 0/,
        'a one-price work renders no chooser');

    const block = work.slice(at, work.indexOf('<!-- --- END: Tier Chooser -->'));
    assert.equal(block.includes('حمایت ویژه'), false, 'the tier copy is not duplicated');
    assert.equal(block.includes('قیمت پایه'), false, 'the tier labels are not duplicated');
    assert.equal(block.includes('تومان'), false, 'the prices are not duplicated');

    const heading = between(work, 'id="tier-chooser-title"', '</h2>');
    assert.ok(heading.includes('خرید نسخه‌ی کامل'), 'the chooser title is the owner\'s sentence');
    assert.ok(block.includes('پرداخت'), 'the chooser buys with the owner\'s verb');

    const paywall = work.slice(work.indexOf('id="paywall-overlay"'), work.indexOf('<!-- --- END: Tier Chooser -->'));
    assert.ok(paywall.includes('class="paywall-title">پایان بخش رایگان</h3>'),
        'the reader paywall keeps the free-end heading');
    const workBuy = between(work, 'id="purchase-premium-btn"', '</button>');
    assert.ok(workBuy.includes('پرداخت'), 'the reader paywall buys with the owner\'s verb');
    assert.equal(workBuy.includes('مطالعه‌ی متن کامل'), false, 'the old buy verb is gone');

    const magazine = read('templates/magazine_template.html');
    assert.equal(magazine.includes('tier-chooser-overlay'), false, 'the magazine has no outside buy button');
    assert.ok(magazine.includes('class="paywall-title">پایان بخش رایگان</h3>'),
        'the magazine paywall keeps the free-end heading');
    const magBuy = between(magazine, 'id="purchase-premium-btn"', '</button>');
    assert.ok(magBuy.includes('پرداخت'), 'the magazine paywall buys with the owner\'s verb');
    assert.equal(magBuy.includes('مطالعه‌ی متن کامل'), false, 'the magazine keeps no old buy verb');
});

test('C9: the page watermark never paints over a modal', () => {
    const reader = read('css/src/16-reader-core.css');
    assert.match(reader, /body:has\(\.auth-modal-overlay\.active\)::before \{\s*content: none;/,
        'every open modal switches the reader watermark off');

    const work = read('templates/template.html');
    assert.match(work, /id="tier-chooser-overlay" class="auth-modal-overlay"/,
        'the chooser is a modal, so the rule covers it');
    assert.match(work, /class="paywall-overlay" id="paywall-overlay"/,
        'the paywall is not a modal and keeps its own look');
});

test('C8: sheet on a phone, centred box above, and the same tier source', () => {
    const css = read('css/src/09-paywall.css');
    assert.match(css, /#tier-chooser-overlay \{\s*align-items: flex-end;/,
        'on a phone the chooser rises from the floor');
    assert.match(css, /#tier-chooser-overlay \.auth-modal-box \{[^}]*width: 100%;/,
        'the sheet takes the phone\'s full width');

    const payments = read('js/src/16-premium-content-payments.js');
    assert.ok(payments.includes("document.querySelector('.paywall-tier-btn.active')"),
        'the purchase still reads the paywall\'s first lit tier');
});
