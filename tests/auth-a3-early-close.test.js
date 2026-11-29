'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { makeHarness } = require('./auth-harness');

const openEarly = (h) => {
    h.el('global-auth-btn').fire('click');
    assert.equal(h.el('auth-modal-overlay').classList.contains('active'), true);
    assert.equal(h.document.body.classList.contains('asb-modal-lock'), true);
};

test('the close button closes an early-opened box and clears the grace timer', async () => {
    const h = makeHarness({ sdk: false });
    openEarly(h);
    await h.advance(1000);
    h.el('close-auth-modal').fire('click');

    assert.equal(h.el('auth-modal-overlay').classList.contains('active'), false);
    assert.equal(h.el('auth-modal-overlay').getAttribute('aria-hidden'), 'true');
    assert.equal(h.document.body.classList.contains('asb-modal-lock'), false);
    await h.advance(5000);
    assert.equal(h.el('auth-status-msg').innerText, '');
});

test('clicking the backdrop leaves an early-opened box open', () => {
    const h = makeHarness({ sdk: false });
    openEarly(h);
    h.el('auth-modal-overlay').fire('click');

    assert.equal(h.el('auth-modal-overlay').classList.contains('active'), true);
    assert.equal(h.document.body.classList.contains('asb-modal-lock'), true);
});

test('Escape closes an early-opened box', () => {
    const h = makeHarness({ sdk: false });
    openEarly(h);
    h.document.fire('keydown', { key: 'Escape' });

    assert.equal(h.el('auth-modal-overlay').classList.contains('active'), false);
    assert.equal(h.document.body.classList.contains('asb-modal-lock'), false);
});

test('normal wiring replaces the early close handlers without duplicates', async () => {
    const h = makeHarness({ sdk: false });
    openEarly(h);
    h.installSdk();
    await h.advance(100);

    const closeNames = h.el('close-auth-modal').listenerNames('click');
    assert.equal(closeNames.filter((name) => name === 'closeLoginModal').length, 1);
    assert.equal(closeNames.includes('earlyCloseLoginModal'), false);
    assert.equal(h.el('auth-modal-overlay').listenerNames('click').includes('earlyOverlayClick'), false);
    assert.equal(h.document.listenerNames('keydown').includes('earlyEscapeClose'), false);
});
