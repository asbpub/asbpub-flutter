'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { makeHarness } = require('./auth-harness');

test('an SDK arriving 1.5s after the click completes the open box', async () => {
    const h = makeHarness({ sdk: false });
    const event = h.el('global-auth-btn').fire('click');
    assert.equal(event.defaultPrevented, true);
    assert.equal(h.el('auth-modal-overlay').classList.contains('active'), true);
    assert.equal(h.el('auth-submit-btn').disabled, true);

    await h.advance(1500);
    h.installSdk();
    await h.advance(100);

    assert.equal(h.el('auth-modal-overlay').classList.contains('active'), true);
    assert.equal(h.turnstile.renders.length, 1);
    assert.equal(h.el('auth-submit-btn').disabled, true);
    h.turnstile.lastOptions.callback('token-late');
    assert.equal(h.el('auth-submit-btn').disabled, false);

    const names = h.el('global-auth-btn').listenerNames('click');
    assert.equal(names.filter((name) => name === 'openLoginModal').length, 1);
    assert.equal(names.includes('earlyGuestClick'), false);
});

test('an SDK arriving after the 3s message clears it and completes the box', async () => {
    const h = makeHarness({ sdk: false });
    h.el('global-auth-btn').fire('click');
    await h.advance(3000);
    assert.notEqual(h.el('auth-status-msg').innerText, '');

    h.installSdk();
    await h.advance(100);

    assert.equal(h.el('auth-status-msg').innerText, '');
    assert.equal(h.turnstile.renders.length, 1);
    h.turnstile.lastOptions.callback('token-late');
    assert.equal(h.el('auth-submit-btn').disabled, false);
});

test('the late SDK starts the checkpoints for the already-open box', async () => {
    const h = makeHarness({ sdk: false });
    h.el('global-auth-btn').fire('click');
    await h.advance(1500);
    h.installSdk();
    await h.advance(100);

    await h.advance(10000);
    assert.equal(h.turnstile.resets.length, 0);
    assert.notEqual(h.el('auth-status-msg').innerText, '');
    await h.advance(35000);
    assert.equal(h.el('auth-submit-btn').disabled, false);
});

test('the first closure timer cannot fire after a later retry finishes', async () => {
    const h = makeHarness({ sdk: false });
    h.el('global-auth-btn').fire('click');
    await h.advance(1500);
    h.installSdk();
    await h.advance(100);
    await h.advance(1500);

    assert.equal(h.el('auth-status-msg').innerText, '');
    await h.advance(5000);
    assert.equal(h.el('auth-status-msg').innerText, '');
});
